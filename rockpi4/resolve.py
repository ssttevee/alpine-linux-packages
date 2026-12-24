"""Resolve the board kernel from an exact Alpine aports release tag."""
import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path

DEFAULT_BRANCH = '3.25'
LOCK = Path(__file__).with_name('alpine-3.25.lock.json')
CURRENT = LOCK.with_name('current.lock.json')
STABLE = {'3.24': LOCK.with_name('alpine.lock.json'), '3.25': LOCK}
GITHUB = 'https://github.com/alpinelinux/aports.git'
GITLAB = 'https://gitlab.alpinelinux.org/alpine/aports.git'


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
        raise ValueError(f'Alpine lock drift; resolved to {result}')
    return result


def recipe_version(text):
    fields = {}
    for line in text.splitlines():
        if re.search(r'\b(pkgver|pkgrel)\s*\+?=', line):
            match = re.fullmatch(r'(pkgver|pkgrel)=([0-9.]+)', line)
            if not match or match[1] in fields:
                raise ValueError('expected unique literal pkgver and pkgrel')
            fields[match[1]] = match[2]
    if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', fields.get('pkgver', '')) or not re.fullmatch(
            r'[0-9]+', fields.get('pkgrel', '')):
        raise ValueError('invalid recipe version')
    return f"{fields['pkgver']}-r{fields['pkgrel']}"


def tag_records(version, lock):
    branch(version)  # Validate before constructing any Git arguments.
    ref = f'refs/tags/v{version}'
    with tempfile.TemporaryDirectory() as repo:
        def git(*args):
            return subprocess.check_output(['git', '-C', repo, *args], text=True)

        git('init', '--bare', '-q')
        git('remote', 'add', 'origin', GITHUB)
        git('fetch', '-q', '--depth=1', '--filter=blob:none', '--no-tags', 'origin', f'{ref}:{ref}')
        tag = git('rev-parse', '--verify', ref + '^{tag}').strip()
        commit = git('rev-parse', '--verify', ref + '^{commit}').strip()
        if lock is None:
            peeled = ref + '^{}'
            remote = git('ls-remote', '--exit-code', GITLAB, ref, peeled)
            expected = [f'{tag}\t{ref}', f'{commit}\t{peeled}']
            if sorted(remote.splitlines()) != sorted(expected):
                raise ValueError(f'GitLab and GitHub disagree on {ref}')
        elif any(lock[name]['commit'] != commit for name in ('alpine-release', 'linux-lts')):
            raise ValueError(f'{ref} moved or lock commits disagree: {commit}')
        records = []
        for name, package in [('alpine-release', 'alpine-base'), ('linux-lts', 'linux-lts')]:
            text = git('cat-file', 'blob', f'{commit}:main/{package}/APKBUILD')
            records.append(dict(name=name, arch='aarch64', commit=commit, version=recipe_version(text)))
        return records


def resolve(version, kernel):
    series = DEFAULT_BRANCH if version is None else branch(version)
    if series not in STABLE:
        raise ValueError('unreviewed Alpine branch; review --candidate first')
    lock = json.loads(STABLE[series].read_text())
    if not isinstance(lock, dict):
        raise ValueError('invalid lock')
    if version is not None and version != lock['version']:
        raise ValueError('requested version differs from lock; review --candidate first')
    version = lock['version']
    if branch(version) != series:
        raise ValueError('lock does not match Alpine branch')
    if kernel == 'current' and series != '3.24':
        raise ValueError('current kernel not qualified for this Alpine release')
    resolved = check(version, tag_records(version, lock), lock)
    if kernel == 'current':
        current = json.loads(CURRENT.read_text())
        row = dict(name='linux-lts', arch='aarch64', **current['linux-lts'])
        resolved = select_current(resolved, [row], current)
        resolved['kernel_source'] = 'edge/main'
    return resolved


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
            resolved = check(version, tag_records(version, None), None)
        else:
            resolved = resolve(version, args.kernel)
    except (ValueError, KeyError, TypeError, OSError, subprocess.CalledProcessError) as exc:
        parser.error(str(exc))
    if args.build_fields:
        kernel = resolved['linux-lts']
        print(resolved['branch'], kernel['version'], kernel['commit'])
    else:
        print(json.dumps(resolved, indent=2))


if __name__ == '__main__':
    main()
