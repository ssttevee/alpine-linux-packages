#!/bin/sh
# Run in the disposable x86_64 Alpine builder, not on the Docker host.
set -eu
export ABUILD_USERDIR="$HOME/.abuild"
cd /work/rockpi4/linux-rockpi4
[ "$(uname -m)" = x86_64 ] && [ "$(abuild -A)" = aarch64 ] || exit 1
export CBUILDROOT=/work/sysroot
export REPODEST=/work/output pkgbasedir=/work/output/staging
: "${SOURCE_DATE_EPOCH:?set to the aports revision timestamp}"
if [ "${1:-build}" != finish ]; then
    mkdir "$REPODEST"
    mkdir -p "$CBUILDROOT"
    apk --usermode --root "$CBUILDROOT" --initdb --arch aarch64 --no-network --no-scripts add
fi
case ${1:-build} in
    build|compile-only)
        if [ -n "${USE_CCACHE:-}" ]; then
            [ "${1:-build}" = compile-only ] && [ "$USE_CCACHE" = 1 ] || exit 2
            export CCACHE_DIR=/ccache CCACHE_MAXSIZE=15G CCACHE_CONFIGPATH=/dev/null
            export CCACHE_TEMPDIR=/work/ccache-tmp CCACHE_COMPILERCHECK=content
        fi
        abuild -d -K validate fetch unpack prepare build
        if [ -n "${USE_CCACHE:-}" ]; then ccache -s; fi ;;
    package-only|finish) test -s src/build-rockpi4.aarch64/vmlinux ;;
    *) exit 2 ;;
esac
out=src/build-rockpi4.aarch64
readelf -h "$out/vmlinux" | grep -q 'Machine:.*AArch64'
release=$(cat "$out/include/config/kernel.release")
case $release in *-rockpi4) ;; *) exit 1 ;; esac
[ "${1:-build}" != compile-only ] || exit 0
unset USE_CCACHE
# Header tools target the build machine. Never label them as native ARM64 tools.
export APKBUILD=$PWD/runtime.APKBUILD
printf '%s\n' '. ./APKBUILD' 'subpackages=linux-rockpi4-doc' > "$APKBUILD"
abuild-keygen -anq
mkdir "$REPODEST/keys"
cp "$ABUILD_USERDIR"/*.rsa.pub "$REPODEST/keys/"
cp "$REPODEST"/keys/*.rsa.pub /etc/apk/keys/
abuild -d -K rootpkg index
cd "$REPODEST/rockpi4/aarch64"
apk verify ./*.apk
# Read the runtime APK, not the fragment or the pre-package build tree.
tar -ixOzf linux-rockpi4-[0-9]*.apk "boot/config-$release" > "$REPODEST/packaged.config"
python3 /work/check_config.py "$REPODEST/packaged.config"
apk --arch aarch64 --repositories-file /dev/null --repository "$REPODEST/rockpi4" --no-network search -x linux-rockpi4 | grep '^linux-rockpi4-'
[ ! -e "$pkgbasedir/linux-rockpi4/usr/share/doc" ]
[ -s "$pkgbasedir/linux-rockpi4/boot/dtbs-rockpi4/rockchip/rk3399-rock-pi-4b-plus.dtb" ]
[ -s "$pkgbasedir/linux-rockpi4/boot/vmlinuz-rockpi4" ]
[ -d "$pkgbasedir/linux-rockpi4/lib/modules/$release" ]
