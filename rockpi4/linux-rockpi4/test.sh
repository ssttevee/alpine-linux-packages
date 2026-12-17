#!/bin/sh
# Run with Alpine ash (or another POSIX shell) against the reference revision.
set -e
python3 -B - "$(dirname "$0")" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
from generate import merge

for fragment in ('# CONFIG_BT is not set', 'CONFIG_BT=y\n# CONFIG_BT is not set'):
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
# Pin the exact config produced by the image project's original 0001 patch.
printf '%s  %s\n' ed1e358fef92c71efbe5c03ea478fe8fe3bf954378874ae9858abafffa1e61ad5d52f8ed4bb31bce828f1cc6c0b4676f880a1890a790a697acb4e9761a2897be rockpi4.aarch64.config | sha512sum -c -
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
