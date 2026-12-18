#!/usr/bin/env bash
# Exercise the offline kernel compile phase with a tiny aport, not Linux.
set -euo pipefail
source "$(dirname "$0")/build.sh"
unset ROCKPI4_CCACHE_VOLUME KERNEL_TRACK
image=$(docker build -q - < "$here/linux-rockpi4/Containerfile")
cache=$(docker volume create --label rockpi4.ccache=trusted-v1)
trap 'cleanup; docker volume rm "$cache" >&2' EXIT
volume=$(docker volume create)
for bad in /work "$cache:/work" "$volume"; do
    if ROCKPI4_CCACHE_VOLUME=$bad volume= check_cache 2>/dev/null; then exit 1; fi
done
cleanup
volume=

probe() {
    volume=$(docker volume create)
    docker run --rm -i --network none -v "$volume:/work" "$image" sh -ec '
        cat > cross-build.sh
        mkdir -p rockpi4/linux-rockpi4
        cd rockpi4/linux-rockpi4
        cat > APKBUILD <<"EOF"
# Maintainer: Compiler Test <test@example.org>
pkgname=linux-rockpi4
pkgver=1
pkgrel=0
pkgdesc="Compiler smoke test"
url="https://example.org"
arch="aarch64"
license="MIT"
options="!check"
package() { return 1; }
build() {
    test "$KBUILD_BUILD_HOST" = rockpi4-builder
    test "$(hostname)" = rockpi4-builder
    out=$srcdir/build-rockpi4.aarch64
    mkdir -p "$out/include/config"
    echo 1-rockpi4 > "$out/include/config/kernel.release"
    echo "int probe(void) { return 4; }" > probe.c
    clang --target=aarch64-alpine-linux-musl -c probe.c -o "$out/vmlinux"
    if test -n "${USE_CCACHE:-}"; then
        ccache --print-stats > /work/stats
    else
        test "$(command -v clang)" = /usr/bin/clang
        test -z "$(ls -A /ccache)"
        echo disabled > /work/stats
    fi
}
EOF
        echo 1700000000 > /work/epoch
    ' < "$here/linux-rockpi4/cross-build.sh"
    compile_kernel
    result=$(docker run --rm --network none -v "$volume:/work" "$image" sh -ec '
        sha256sum rockpi4/linux-rockpi4/src/build-rockpi4.aarch64/vmlinux
        cat stats
    ')
    digest=${result%% *}
    stats=${result#*$'\n'}
    [[ ${baseline:-$digest} == "$digest" ]]
    cleanup
    volume=
}
probe
[[ $stats == disabled ]]
baseline=$digest
export ROCKPI4_CCACHE_VOLUME=$cache
probe
awk '$1=="cache_miss" { misses=$2 } END {exit misses!=1}' <<< "$stats"
probe
awk '$1=="direct_cache_hit" || $1=="preprocessed_cache_hit" { hits+=$2 } END {exit hits!=1}' <<< "$stats"
KERNEL_TRACK=current probe
awk '$1=="cache_miss" { misses=$2 } END {exit misses!=2}' <<< "$stats"
unset ROCKPI4_CCACHE_VOLUME
probe
[[ $stats == disabled ]]
echo "PASS: disabled, cold miss, warm hit, track miss, disabled; AArch64 SHA256 $baseline"
