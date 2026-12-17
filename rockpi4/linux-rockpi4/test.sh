#!/bin/sh
# Run with Alpine ash (or another POSIX shell) against the reference revision.
set -e
python3 -B - "$(dirname "$0")" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
from generate import merge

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
[ "$pkgname-$pkgver-r$pkgrel" = linux-rockpi4-6.18.44-r0 ]
[ "$arch" = aarch64 ]
[ "$_flavors" = ' rockpi4' ]
[ "$subpackages" = 'linux-rockpi4-dev:_dev:aarch64 linux-rockpi4-doc' ]
[ -z "$provider_priority" ]
# Check that only the audio fragment extends the known-good baseline.
python3 - <<'PY'
import hashlib, pathlib
config = pathlib.Path('rockpi4.aarch64.config').read_bytes()
tail = (b'# Analog jack: the upstream 4B+ DT connects I2S0 to the ES8316 codec.\n'
        b'CONFIG_SND_SOC_ES8316=m\nCONFIG_SND_AUDIO_GRAPH_CARD=m\n')
if not config.endswith(tail):
    raise SystemExit('missing audio modules')
if hashlib.sha512(config[:-len(tail)]).hexdigest() != 'ed1e358fef92c71efbe5c03ea478fe8fe3bf954378874ae9858abafffa1e61ad5d52f8ed4bb31bce828f1cc6c0b4676f880a1890a790a697acb4e9761a2897be':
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
