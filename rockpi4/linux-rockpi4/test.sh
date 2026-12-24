#!/bin/sh
# Run with Alpine ash (or another POSIX shell) against the reference revision.
set -e
python3 -B - "$(dirname "$0")" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
from pathlib import Path
from generate import merge

here = Path(sys.argv[1])
inputs = merge('', (here / 'rockpi4.config').read_text()).splitlines()
inputs = {line for line in inputs if line.startswith('CONFIG_')}
if len(inputs) != 18:
    raise SystemExit('expected 18 explicit board selections')
from check_config import requirements, check
required = requirements()
if len(required) != 31 or not inputs <= required:
    raise SystemExit('expected 31 requirements including all board selections')
check('\n'.join(required))
for setting in required:
    wrong = setting[:-1] + ('m' if setting.endswith('y') else 'y')
    for replacement in ('', wrong, setting + '\n' + wrong):
        try:
            check('\n'.join(required - {setting}) + '\n' + replacement)
        except SystemExit as error:
            if setting not in str(error):
                raise
            continue
        raise SystemExit(f'failed to enforce {setting}')

if merge('# CONFIG_TEST is not set\n', 'CONFIG_TEST=m') != 'CONFIG_TEST=m\n':
    raise SystemExit('module selection was not applied')
for fragment in ('# CONFIG_BT is not set', 'CONFIG_BT=y\n# CONFIG_BT is not set',
                 'CONFIG_BT=y\nCONFIG_BT=m', 'CONFIG_BT=n'):
    try:
        merge('CONFIG_BT=m\n', fragment)
    except SystemExit:
        continue
    raise SystemExit('accepted an explicit Kconfig disable')
PY
cd "${1:?usage: sh test.sh /path/to/generated/linux-rockpi4}"
unset FLAVOR _flavors provider_priority
CARCH=aarch64 CBUILD_ARCH=aarch64 srcdir=$PWD/src
. ./APKBUILD
expected=${2:-7.3.9-r0}
[ "$pkgname-$pkgver-r$pkgrel" = "linux-rockpi4-$expected" ] || {
    echo "Expected linux-rockpi4-$expected, got $pkgname-$pkgver-r$pkgrel" >&2
    exit 1
}
[ "$arch" = aarch64 ]
[ "$_flavors" = ' rockpi4' ]
[ "$subpackages" = 'linux-rockpi4-dev:_dev:aarch64 linux-rockpi4-doc' ]
[ -z "$provider_priority" ]
# Check that only the audio fragment extends the known-good baseline.
python3 - "$expected" <<'PY'
import hashlib, pathlib, sys
baselines = {
    '7.3.10-r0': 'e4a9315c0b760d40146f98450ce7e8a075f00561aa98fee3a30375fb40ed427b15802bdfeb60edb14f3455cef3a547115ff60d046827446f1c16edaa135138d5',
    '7.3.9-r0': 'e4a9315c0b760d40146f98450ce7e8a075f00561aa98fee3a30375fb40ed427b15802bdfeb60edb14f3455cef3a547115ff60d046827446f1c16edaa135138d5',
    '6.18.70-r0': 'cfed95f1c0e4d8e302715ea71fbf8e1d6167ecb33ec899f21201663d9e0269af0d331b52b0c9966ddb83d45dcb74b683bbf17a27ab3086246f4737d7d066c6e7',
    '6.18.68-r0': 'cfed95f1c0e4d8e302715ea71fbf8e1d6167ecb33ec899f21201663d9e0269af0d331b52b0c9966ddb83d45dcb74b683bbf17a27ab3086246f4737d7d066c6e7',
    '6.18.60-r0': 'cfed95f1c0e4d8e302715ea71fbf8e1d6167ecb33ec899f21201663d9e0269af0d331b52b0c9966ddb83d45dcb74b683bbf17a27ab3086246f4737d7d066c6e7',
    '6.18.44-r0': '9d6b0f3290b58cc098b678375c9481b42da9e43d8d2f7d5eee0b4b22e09118c02bf6940334a8ec066eba2ad689f160a74e79ff4f0d38775102526a8c73c216a8',
}
config = pathlib.Path('rockpi4.aarch64.config').read_bytes()
tail = (b'# Analog jack: the upstream 4B+ DT connects I2S0 to the ES8316 codec.\n'
        b'CONFIG_SND_SOC_ES8316=m\nCONFIG_SND_AUDIO_GRAPH_CARD=m\n')
if not config.endswith(tail):
    raise SystemExit('missing audio modules')
if hashlib.sha512(config[:-len(tail)]).hexdigest() != baselines.get(sys.argv[1]):
    raise SystemExit('baseline configuration changed')
PY
# abuild pairs checksums with sources by position, including remote files.
set -- $sha512sums
for file in $source; do
    case $file in
        *::*) [ "$2" = "${file%%::*}" ] ;;
        *://*) [ "$2" = "${file##*/}" ] ;;
        *) [ "$2" = "$file" ]; printf '%s  %s\n' "$1" "$2" | sha512sum -c - ;;
    esac
    shift 2
done
[ "$#" -eq 0 ]
