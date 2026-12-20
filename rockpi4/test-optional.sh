#!/usr/bin/env bash
# Test the opt-in export without preparing or compiling Linux.
set -euo pipefail
cd "$(dirname "$0")"
source ./build.sh

for mode in '' 01 2 true '1 '; do
    status=0
    msg=$(ROCKPI4_WITH_TOOLS=$mode bash build.sh --check 2>&1) || status=$?
    if [[ $status != 2 || $msg != *ROCKPI4_WITH_TOOLS* ]]; then
        printf 'Did not reject ROCKPI4_WITH_TOOLS=%q\n' "$mode" >&2
        exit 1
    fi
done

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
# Check main's dispatch separately from the real signed builds below.
for mode in unset 0 1; do
    (
        unset ROCKPI4_WITH_TOOLS ROCKPI4_CCACHE_VOLUME
        if [[ $mode != unset ]]; then ROCKPI4_WITH_TOOLS=$mode; fi
        resolve_release() { kernel_version=test; }
        firmware() { :; }
        loader() { :; }
        prepare_kernel() { :; }
        kernel() { :; }
        optional_packages() { touch "$out/optional"; }
        check_export() {
            if [[ $mode == 1 ]]; then
                [[ $1 == 5 && -f $out/optional ]] || { echo 'Missing five-package export' >&2; exit 1; }
            else
                [[ $1 == 3 && ! -e $out/optional ]]
            fi
        }
        main "$scratch/$mode"
    )
done

resolve_release ${ALPINE_VERSION+"$ALPINE_VERSION"}
out=$scratch/result
mkdir -p "$out"/{keys,aarch64}
firmware
loader
optional_packages
check_export 4
[[ -s $out/aarch64/rockpi4-tools-0.3.0-r0.apk ]]
[[ -s $out/aarch64/rockpi4b-plus-ucm-1.0.0-r0.apk ]]

keys=("$out"/keys/*.rsa.pub)
mv "${keys[0]}" "$scratch/key"
cp "${keys[1]}" "${keys[0]}"
if check_export 4; then echo 'Accepted duplicate key' >&2; exit 1; fi
mv "${keys[1]}" "$scratch/other"
cp "$scratch/key" "${keys[1]}"
if check_export 4; then echo 'Accepted swapped keys' >&2; exit 1; fi
mv "$scratch/key" "${keys[0]}"
mv "$scratch/other" "${keys[1]}"

# A valid APK twice plus an unused key passes simple count and union-trust checks.
tools=$out/aarch64/rockpi4-tools-0.3.0-r0.apk
ucm=$out/aarch64/rockpi4b-plus-ucm-1.0.0-r0.apk
mv "$ucm" "$scratch/original.apk"
cp "$tools" "$ucm"
if check_export 4; then echo 'Accepted reused signer' >&2; exit 1; fi
mv "$scratch/original.apk" "$ucm"
mv "$ucm" "$out/aarch64/unexpected.apk"
if check_export 4; then echo 'Accepted renamed package' >&2; exit 1; fi
