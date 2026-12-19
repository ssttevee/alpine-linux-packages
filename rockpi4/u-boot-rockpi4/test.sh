#!/bin/sh
# Run in the disposable Alpine builder; no block devices or release keys required.
set -eu
cd "$HOME/rockpi4/u-boot-rockpi4"
test -s APKBUILD || { echo 'Missing u-boot-rockpi4 recipe' >&2; exit 1; }
mkdir -p "$CBUILDROOT"
apk --usermode --root "$CBUILDROOT" --initdb --arch aarch64 --no-network --no-scripts add
export ABUILD_USERDIR="$HOME/.abuild" REPODEST="$HOME/packages"
abuild-keygen -anq
cp "$ABUILD_USERDIR"/*.rsa.pub /etc/apk/keys/
# Use U-Boot's external dtc + pylibfdt path on 3.25; leave 3.24 unchanged.
case $(cat /etc/alpine-release) in
    3.25.*) export MAKEFLAGS="$MAKEFLAGS DTC=/usr/bin/dtc" ;;
esac
abuild -d -K -s "$HOME/distfiles"
# abuild skips automatic check() for cross builds.
abuild -d check
repo=$HOME/packages/rockpi4
apk verify "$repo"/aarch64/u-boot-rockpi4-*.apk
apk --usermode --arch aarch64 --root "$CBUILDROOT" --no-network --keys-dir /etc/apk/keys --repositories-file /dev/null -X "$repo" add u-boot-rockpi4
file=usr/share/u-boot/rock-pi-4-rk3399/u-boot-rockchip.bin
cmp "$CBUILDROOT/$file" src/u-boot-*/u-boot-rockchip.bin
sha256sum "$CBUILDROOT/$file"
# Only the firmware blob belongs in this package, never install/upgrade hooks.
for a in "$repo"/aarch64/u-boot-rockpi4-*.apk; do
    tar --ignore-zeros -tzf "$a" 2>/dev/null > contents
    grep -Fxq "$file" contents
    if grep -Ev '(^\.SIGN\.|^\.PKGINFO$|/$|^usr/share/u-boot/rock-pi-4-rk3399/u-boot-rockchip\.bin$)' contents; then exit 1; fi
done
