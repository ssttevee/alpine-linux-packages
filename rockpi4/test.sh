#!/usr/bin/env bash
# Exercise all downloads and the two smaller builds, never compile Linux.
set -euo pipefail
cd "$(dirname "$0")"
source ./build.sh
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
[[ -s $out/aarch64/u-boot-rockpi4-2026.07-r1.apk ]]
[[ -s $out/aarch64/rockpi4b-plus-firmware-1.0.0-r1.apk ]]
prepare_kernel
