"""Generate a standalone linux-rockpi4 aport from a trusted aports commit."""

import argparse
import hashlib
import io
from pathlib import Path
import re
import subprocess
import tarfile


def merge(base, fragment):
    # Replace existing settings in situ, append missing defconfig entries in order.
    lines = base.splitlines()
    positions = {}
    for index, line in enumerate(lines):
        match = re.match(r'(?:# )?(CONFIG_\w+)(?:=| is not set$)', line)
        if match:
            positions[match[1]] = index
    seen = set()
    for line in fragment.splitlines():
        if re.match(r'# CONFIG_\w+ is not set', line):
            raise SystemExit(f'Explicit disable not allowed: {line}')
        if not line or line.startswith('#'):
            lines.append(line)
            continue
        key = line.partition('=')[0]
        if not re.fullmatch(r'CONFIG_\w+=[ym]', line) or key in seen:
            raise SystemExit(f'Invalid or duplicate selection: {line}')
        seen.add(key)
        if key in positions:
            lines[positions[key]] = line
        else:
            lines.append(line)
    return '\n'.join(lines) + '\n'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('aports', type=Path)
    parser.add_argument('commit', help='full 40-character aports commit ID')
    parser.add_argument('output', type=Path, help='new directory outside aports')
    args = parser.parse_args()
    repo = args.aports.resolve()
    out = args.output.resolve()
    if not re.fullmatch('[0-9a-f]{40}', args.commit):
        parser.error('expected a full commit ID')
    if repo in out.parents or out.exists():
        parser.error('output must be a new directory outside aports')

    archive = subprocess.check_output([
        'git', '-c', f'safe.directory={repo}', '-C', repo, 'archive',
        f'{args.commit}:main/linux-lts',
    ])
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
        files = {}
        for item in tar:
            if not item.isfile() or '/' in item.name:
                parser.error(f'unexpected upstream entry: {item.name}')
            stream = tar.extractfile(item)
            assert stream is not None
            files[item.name] = stream.read()

    fragment = Path(__file__).with_name('rockpi4.config').read_text()
    name = 'rockpi4.aarch64.config'
    files[name] = merge(files['lts.aarch64.config'].decode(), fragment).encode()
    checksum = hashlib.sha512(files[name]).hexdigest()
    recipe = files['APKBUILD'].decode()
    if '${FLAVOR}.${CARCH}.config"' not in recipe:
        parser.error('upstream custom flavor hook missing')
    recipe, count = re.subn(r'^arch=.*$', 'arch="aarch64"', recipe, flags=re.M)
    # FLAVOR appends to source; abuild verifies checksums in that same order.
    if count != 1 or not recipe.endswith('\n"\n') or 'sha512sums="\n' not in recipe:
        parser.error('upstream APKBUILD layout changed')
    recipe = recipe[:-2] + f'{checksum}  {name}\n"\n'
    files['APKBUILD'] = ('FLAVOR=rockpi4\n' + recipe).encode()

    out.mkdir(parents=True)
    for filename, data in files.items():
        (out / filename).write_bytes(data)
    print(f'{out}: {args.commit} {checksum}  {name}')


if __name__ == '__main__':
    main()
