"""Resolve the board kernel from Alpine's authenticated aarch64 main index."""
import argparse
import json
import re
import subprocess
from pathlib import Path

LOCK = Path(__file__).with_name('alpine.lock.json')
CURRENT = LOCK.with_name('current.lock.json')


def branch(version):
    if not re.fullmatch(r'3\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)', version):
        raise ValueError('expected Alpine 3.MINOR.PATCH')
    return version.rsplit('.', 1)[0]


def query(series, *, edge=False):
    repo = 'edge' if edge else f'v{series}'
    packages = ['linux-lts'] if edge else ['alpine-release', 'linux-lts']
    # apk verifies and reads the same index. Never include the builder's installed DB.
    return json.loads(subprocess.check_output([
        'docker', 'run', '--rm', f'alpine:{series}', 'apk', '--arch', 'aarch64',
        '--keys-dir', '/usr/share/apk/keys/aarch64', '--repositories-file', '/dev/null',
        '-X', f'https://dl-cdn.alpinelinux.org/alpine/{repo}/main', '--no-cache',
        'query', '--from=repositories', '--all-matches', '--format', 'json',
        '--fields', 'name,version,arch,commit', *packages]))


def select_current(stable, records, lock):
    if not isinstance(lock, dict) or stable['version'] != lock['version']:
        raise ValueError('current kernel not qualified for this Alpine release')
    if len(records) != 1 or records[0]['name'] != 'linux-lts':
        raise ValueError('expected one edge kernel')
    release = dict(name='alpine-release', arch=stable['arch'], **stable['alpine-release'])
    return check(stable['version'], [release, *records],
                 dict(stable, **{'linux-lts': lock['linux-lts']}))


def check(version, records, lock):
    result: dict = {'version': version, 'branch': branch(version), 'arch': 'aarch64'}
    for name in ('alpine-release', 'linux-lts'):
        matches = [r for r in records if r['name'] == name]
        if len(matches) != 1 or matches[0]['arch'] != result['arch']:
            raise ValueError(f'expected one aarch64 {name} record')
        record = matches[0]
        if not re.fullmatch(r'[0-9a-f]{40}', record['commit']):
            raise ValueError(f'invalid {name} aports commit')
        if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+-r[0-9]+', record['version']):
            raise ValueError(f'invalid {name} version')
        result[name] = {k: record[k] for k in ('version', 'commit')}
    if result['alpine-release']['version'].split('-')[0] != version:
        raise ValueError(f"requested {version}, main offers {result['alpine-release']['version']}")
    if lock != result and lock is not None:
        raise ValueError(f'Alpine lock drift; signed index resolves to {result}')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version', nargs='?')
    parser.add_argument('--kernel', choices=('lts', 'current'), default='lts')
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--candidate', action='store_true', help='print proposed lock without comparing')
    modes.add_argument('--build-fields', action='store_true', help=argparse.SUPPRESS)
    args = parser.parse_args()
    try:
        version = args.version
        if args.candidate:
            if args.kernel != 'lts':
                parser.error('--candidate updates the stable lock only')
            if not args.version:
                parser.error('--candidate requires a version')
            lock = None
        else:
            lock = json.loads(LOCK.read_text())
            if not isinstance(lock, dict):
                raise ValueError('invalid lock')
            if args.version is not None and args.version != lock['version']:
                raise ValueError('requested version differs from lock; review --candidate first')
            version = lock['version']
        resolved = check(version, query(branch(version)), lock)
        if args.kernel == 'current':
            resolved = select_current(resolved, query(resolved['branch'], edge=True),
                                      json.loads(CURRENT.read_text()))
            resolved['kernel_source'] = 'edge/main'
    except (ValueError, KeyError, TypeError, OSError, subprocess.CalledProcessError) as exc:
        parser.error(str(exc))
    if args.build_fields:
        kernel = resolved['linux-lts']
        print(resolved['branch'], kernel['version'], kernel['commit'])
    else:
        print(json.dumps(resolved, indent=2))


if __name__ == '__main__':
    main()
