import copy
import json
import unittest
from pathlib import Path

import resolve


class Resolution(unittest.TestCase):
    def setUp(self):
        self.lock = json.loads(Path(resolve.LOCK).read_text())
        self.records = [dict(name=name, arch='aarch64', **self.lock[name])
                        for name in ('alpine-release', 'linux-lts')]

    def test_match(self):
        self.assertEqual(resolve.check(self.lock['version'], self.records, self.lock), self.lock)

    def test_current_track(self):
        current = json.loads(resolve.CURRENT.read_text())
        row = dict(name='linux-lts', arch='aarch64', **current['linux-lts'])
        selected = resolve.select_current(self.lock, [row], current)
        self.assertEqual(selected['linux-lts'], current['linux-lts'])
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
