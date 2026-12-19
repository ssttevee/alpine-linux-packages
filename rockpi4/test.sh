#!/usr/bin/env bash
# Exercise all downloads and the two smaller builds, never compile Linux.
set -euo pipefail
cd "$(dirname "$0")"
source ./build.sh
if [[ $# -gt 1 || ( $# == 1 && $1 != --resolve-only ) ]]; then
    echo 'Usage: bash test.sh [--resolve-only]' >&2
    exit 2
fi
python3 -B test_resolve.py
if [[ ! -v ALPINE_VERSION && ${KERNEL_TRACK-lts} == lts ]]; then
    bash build.sh --check | python3 -c '
import json, sys
with open("alpine-3.25.lock.json") as lock:
    if json.load(sys.stdin) != json.load(lock):
        sys.exit("Unexpected default --check release")'
fi
resolve_release ${ALPINE_VERSION+"$ALPINE_VERSION"}
if [[ ${1-} == --resolve-only ]]; then
    printf 'v%s linux-lts %s %s\n' "$branch" "$kernel_version" "$rev"
    exit 0
fi
scratch=$(mktemp -d)
trap 'cleanup; rm -rf "$scratch"' EXIT
if bash build.sh "$scratch"; then exit 1; fi
if bash build.sh; then exit 1; fi
out=$scratch/result
mkdir -p "$out"/{keys,aarch64}
firmware
loader
check_export 2
touch "$out/keys/unexpected.rsa"
if check_export 2; then echo 'accepted unexpected key file' >&2; exit 1; fi
rm "$out/keys/unexpected.rsa"
[[ -s $out/aarch64/u-boot-rockpi4-2026.07-r2.apk ]]
[[ -s $out/aarch64/rockpi4b-plus-firmware-1.0.0-r1.apk ]]
prepare_kernel
