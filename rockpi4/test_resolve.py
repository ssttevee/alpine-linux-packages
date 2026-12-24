import copy
import io
import json
import unittest
from unittest.mock import patch

import resolve


class Resolution(unittest.TestCase):
    def setUp(self):
        self.lock = json.loads(resolve.STABLE['3.24'].read_text())
        self.records = [dict(name=name, arch='aarch64', **self.lock[name])
                        for name in ('alpine-release', 'linux-lts')]

    def test_tag_locks(self):
        for series, version, kernel, commit in (
                ('3.24', '3.24.4', '6.18.60-r0', '105b835acd9971b9770fb61f5a1ddcc133c180dc'),
                ('3.25', '3.25.1', '7.3.9-r0', '23591324c1a3658d08c79dbf8ddda4dec89627a4')):
            with self.subTest(series=series):
                self.assertEqual(json.loads(resolve.STABLE[series].read_text()), {
                    'version': version, 'branch': series, 'arch': 'aarch64',
                    'alpine-release': {'version': version + '-r0', 'commit': commit},
                    'linux-lts': {'version': kernel, 'commit': commit}})

    def test_match(self):
        self.assertEqual(resolve.check(self.lock['version'], self.records, self.lock), self.lock)

    def test_stable_selection(self):
        for version, series in [('3.24.4', '3.24'), ('3.25.1', '3.25'), (None, '3.25')]:
            lock = json.loads(resolve.STABLE[series].read_text())
            with patch.object(resolve, 'query', side_effect=AssertionError('live index')), \
                    patch.object(resolve, 'tag_records',
                                 return_value=[dict(name=n, arch='aarch64', **lock[n])
                                               for n in ('alpine-release', 'linux-lts')]) as tags:
                self.assertEqual(resolve.resolve(version, 'lts'), lock)
                tags.assert_called_once_with(lock['version'], lock)
        with patch.object(resolve, 'tag_records') as query:
            for version, track in [(None, 'current'), ('3.25.1', 'current'),
                                   ('3.25.0', 'lts'), ('3.26.0', 'lts')]:
                with self.assertRaises(ValueError):
                    resolve.resolve(version, track)
            query.assert_not_called()

    def test_current_track(self):
        current = json.loads(resolve.CURRENT.read_text())
        row = dict(name='linux-lts', arch='aarch64', **current['linux-lts'])
        selected = resolve.select_current(self.lock, [row], current)
        with patch.object(resolve, 'query', side_effect=AssertionError('live index')), \
                patch.object(resolve, 'tag_records', return_value=self.records):
            self.assertEqual(resolve.resolve('3.24.4', 'current'), dict(selected, kernel_source='edge/main'))
        self.assertEqual(selected['linux-lts'], current['linux-lts'])
        self.assertEqual(selected['linux-lts'], {
            'version': '7.3.10-r0', 'commit': '772649b9a3d703828c5419e5294287a055515e5d'})
        self.assertEqual(selected['alpine-release'], self.lock['alpine-release'])
        self.assertEqual(selected['branch'], '3.24')
        self.assertNotEqual(selected['linux-lts'], self.lock['linux-lts'])
        for bad in ([], [row, row], [dict(row, commit='a'*40)], [dict(row, arch='x86_64')]):
            with self.assertRaises(ValueError):
                resolve.select_current(self.lock, bad, current)
        with self.assertRaises(ValueError):
            resolve.select_current(dict(self.lock, version='3.25.0'), [row], current)

    def test_candidate(self):
        with patch('sys.argv', ['resolve.py', '--candidate', '3.24.4']), \
                patch('sys.stdout', new_callable=io.StringIO) as output, \
                patch.object(resolve, 'query', side_effect=AssertionError('live index')), \
                patch.object(resolve, 'tag_records', return_value=self.records) as tags:
            resolve.main()
            tags.assert_called_once_with('3.24.4', None)
            self.assertEqual(json.loads(output.getvalue()), self.lock)

    def test_tag_verification(self):
        ref = 'refs/tags/v3.24.4'
        tag = 'a' * 40
        sha = self.lock['linux-lts']['commit']
        remote = f'{tag}\t{ref}\n{sha}\t{ref}^{{}}\n'

        def fixture(cmd, **kwargs):
            if 'ls-remote' in cmd:
                self.assertIn(resolve.GITLAB, cmd)
                return advertised
            if 'fetch' in cmd:
                self.assertIn(f'{ref}:{ref}', cmd)
            if 'rev-parse' in cmd:
                return tag if cmd[-1] == ref + '^{tag}' else sha
            if 'cat-file' in cmd:
                return {sha + ':main/alpine-base/APKBUILD': 'pkgver=3.24.4\npkgrel=0',
                        sha + ':main/linux-lts/APKBUILD': 'pkgver=6.18.60\npkgrel=0'}[cmd[-1]]
            return ''

        with patch.object(resolve.subprocess, 'check_output', side_effect=fixture):
            advertised = remote
            self.assertEqual(resolve.tag_records('3.24.4', None), self.records)
            for advertised in ('', remote.replace('tags/', 'heads/'), remote.replace(tag, 'b'*40),
                               remote.replace(sha, 'b'*40), remote.splitlines()[0], remote * 2):
                with self.assertRaisesRegex(ValueError, 'disagree'):
                    resolve.tag_records('3.24.4', None)
            for name in ('alpine-release', 'linux-lts'):
                lock = copy.deepcopy(self.lock)
                lock[name]['commit'] = 'b'*40
                with self.assertRaisesRegex(ValueError, 'moved'):
                    resolve.tag_records('3.24.4', lock)

    def test_literal_recipes(self):
        valid = 'pkgver=7.3.9\npkgrel=1\n'
        self.assertEqual(resolve.recipe_version(valid + 'exit 1\n'), '7.3.9-r1')
        for bad in ('pkgver=7.3.9', 'pkgrel=0', valid * 2, valid + 'pkgrel=$rev',
                    valid + 'export pkgrel=2', 'pkgver=$(false)\npkgrel=1',
                    'pkgver=7.3.9\npkgrel=1; exit 0', 'pkgver=7.3.9\npkgrel=1.2'):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                resolve.recipe_version(bad)

    def test_invalid_version(self):
        for version in ('', 'edge', '3.24', '3.24.4\n', 'v3.24.4', '3.24.04'):
            with self.assertRaises(ValueError):
                resolve.branch(version)
            with patch.object(resolve.subprocess, 'check_output') as git:
                with self.assertRaises(ValueError):
                    resolve.tag_records(version, None)
                git.assert_not_called()

    def test_drift(self):
        for index in range(2):
            for key, value in [('version', '3.24.4-r99'), ('commit', 'a'*40),
                               ('arch', 'x86_64'), ('commit', 'short')]:
                records = copy.deepcopy(self.records)
                records[index][key] = value
                with self.assertRaises(ValueError):
                    resolve.check(self.lock['version'], records, self.lock)
        for records in ([], self.records[:1], self.records * 2):
            with self.assertRaises(ValueError):
                resolve.check(self.lock['version'], records, self.lock)
        with self.assertRaises(ValueError):
            resolve.check('3.24.999', self.records, None)


if __name__ == '__main__':
    unittest.main()
