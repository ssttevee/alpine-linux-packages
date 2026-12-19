#!/usr/bin/env bash
# Resolve and test the generated recipe, then run Kconfig, never the kernel build.
set -euo pipefail
source "$(dirname "$0")/build.sh"
resolve_release "${ALPINE_VERSION:?set ALPINE_VERSION}"
trap cleanup EXIT
prepare_kernel

docker run --rm --network none -v "$volume:/work" "$image" sh -ec '
    cd rockpi4/linux-rockpi4
    if ! abuild -d -K unpack prepare > /tmp/prepare.log 2>&1; then
        tail -100 /tmp/prepare.log >&2
        exit 1
    fi
    mkdir config-out
    cp rockpi4.aarch64.config config-out/.config
    make -C src/linux-*/ O="$PWD/config-out" ARCH=arm64 LLVM=1 olddefconfig
    python3 /work/check_config.py config-out/.config
'
