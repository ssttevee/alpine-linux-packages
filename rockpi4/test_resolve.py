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
