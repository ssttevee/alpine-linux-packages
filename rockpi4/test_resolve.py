import copy
import json
import unittest
from unittest.mock import patch

import resolve


class Resolution(unittest.TestCase):
    def setUp(self):
        self.lock = json.loads(resolve.STABLE['3.24'].read_text())
        self.records = [dict(name=name, arch='aarch64', **self.lock[name])
                        for name in ('alpine-release', 'linux-lts')]

    def test_match(self):
        self.assertEqual(resolve.check(self.lock['version'], self.records, self.lock), self.lock)

    def test_stable_selection(self):
        self.assertEqual(self.lock['version'], '3.24.4')
        self.assertEqual(self.lock['linux-lts'], {
            'version': '6.18.70-r0', 'commit': '358409ac212c1a82274cb677e76e883dd2482189'})
        with patch.object(resolve, 'query', return_value=self.records) as query:
            self.assertEqual(resolve.resolve('3.24.4', 'lts'), self.lock)
            query.assert_called_once_with('3.24')
        stable = json.loads(resolve.STABLE['3.25'].read_text())
        records = [dict(name=name, arch='aarch64', **stable[name])
                   for name in ('alpine-release', 'linux-lts')]
        with patch.object(resolve, 'query', return_value=records) as query:
            selected = resolve.resolve(None, 'lts')
            self.assertEqual(selected['version'], '3.25.1')
            self.assertEqual(selected, stable)
            self.assertEqual(selected['linux-lts'], {
                'version': '7.3.10-r0', 'commit': 'ce7676f682c4ee3534dce9e7c57ffc98942e9820'})
            query.assert_called_once_with('3.25')
            self.assertEqual(resolve.resolve('3.25.1', 'lts'), selected)
            records[1]['version'] = '7.3.10-r1'
            with self.assertRaisesRegex(ValueError, 'drift'):
                resolve.resolve('3.25.1', 'lts')
        with patch.object(resolve, 'query') as query:
            for version, track in [(None, 'current'), ('3.25.1', 'current'),
                                   ('3.25.0', 'lts'), ('3.26.0', 'lts')]:
                with self.assertRaises(ValueError):
                    resolve.resolve(version, track)
            query.assert_not_called()

    def test_current_track(self):
        current = json.loads(resolve.CURRENT.read_text())
        row = dict(name='linux-lts', arch='aarch64', **current['linux-lts'])
        selected = resolve.select_current(self.lock, [row], current)
        with patch.object(resolve, 'query', side_effect=[self.records, [row]]) as query:
            self.assertEqual(resolve.resolve('3.24.4', 'current'), dict(selected, kernel_source='edge/main'))
            query.assert_called_with('3.24', edge=True)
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

    def test_invalid_version(self):
        for version in ('', 'edge', '3.24', '3.24.4\n', 'v3.24.4', '3.24.04'):
            with self.assertRaises(ValueError):
                resolve.branch(version)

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
