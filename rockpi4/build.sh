#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
volume=
trust=(--tmpfs /etc/apk/keys:uid=10000,gid=10000,mode=0755)

cleanup() {
    if [[ -n $volume ]]; then docker volume rm "$volume" >&2; fi
}

# Stream only the tested runtime APK and its original-named public key.
export_apk='mkdir -p keys aarch64
cp "$HOME"/.abuild/*.rsa.pub keys/
cp "$HOME/packages/rockpi4/aarch64/$1.apk" aarch64/
tar cf - keys aarch64'

firmware() {
    tar -C "$here/rockpi4b-plus-firmware" -cf - APKBUILD test.sh |
        docker run --rm -i alpine:3.24 sh -ec '
            mkdir /test; cd /test; tar xf -
            sh test.sh >&2
            HOME=/home/builder
            '"$export_apk" sh rockpi4b-plus-firmware-1.0.0-r1 |
        tar --keep-old-files -C "$out" -xf -
}

loader() {
    local image
    image=$(docker build -q - < "$here/u-boot-rockpi4/Containerfile")
    tar -C "$here/u-boot-rockpi4" -cf - APKBUILD test.sh |
        docker run --rm -i "${trust[@]}" "$image" sh -ec '
            tar xf -; mkdir -p rockpi4/u-boot-rockpi4 distfiles
            mv APKBUILD rockpi4/u-boot-rockpi4/
            sh test.sh >&2
            '"$export_apk" sh u-boot-rockpi4-2026.07-r1 |
        tar --keep-old-files -C "$out" -xf -
}

prepare_kernel() {
    local rev=7a743fa4d6c109024cf7238a82de6cdea06783ac
    image=$(docker build -q - < "$here/linux-rockpi4/Containerfile")
    volume=$(docker volume create)
    tar -C "$here/linux-rockpi4" -cf - generate.py rockpi4.config test.sh cross-build.sh |
        docker run --rm -i -v "$volume:/work" "$image" sh -ec '
            tar xf -
            git init -q aports
            git -C aports remote add origin https://github.com/alpinelinux/aports.git
            git -C aports fetch --depth=1 --filter=blob:none origin "$1"
            test "$(git -C aports rev-parse FETCH_HEAD)" = "$1"
            git -C aports show -s --format=%ct "$1" > epoch
            python3 generate.py aports "$1" rockpi4/linux-rockpi4
            sh test.sh rockpi4/linux-rockpi4 6.18.68-r0
            cd rockpi4/linux-rockpi4
            # abuild tries the Alpine mirror first, then the original kernel.org URL.
            export DISTFILES_MIRROR=https://distfiles.alpinelinux.org/distfiles/v3.24
            abuild -d validate fetch
        ' sh "$rev"
}

kernel() {
    docker run --rm --network none -v "$volume:/work" "${trust[@]}" "$image" sh -ec '
        export SOURCE_DATE_EPOCH=$(cat epoch)
        sh cross-build.sh >&2
        cd output
        mkdir aarch64
        mv rockpi4/aarch64/linux-rockpi4-6.18.68-r0.apk aarch64/
        tar cf - keys aarch64
    ' | tar --keep-old-files -C "$out" -xf -
}

check_export() (
    shopt -s dotglob nullglob
    local entries=("$out"/*) key_files=("$out"/keys/*) apk_files=("$out"/aarch64/*)
    local keys=("$out"/keys/*.rsa.pub) packages=("$out"/aarch64/*.apk)
    [[ ${#entries[@]} == 2 && ${#keys[@]} == "$1" && ${#packages[@]} == "$1" &&
        ${#key_files[@]} == "$1" && ${#apk_files[@]} == "$1" ]] || return 1
    for file in "${keys[@]}" "${packages[@]}"; do
        [[ -f $file && ! -L $file && -s $file ]] || return 1
    done
    tar -C "$out" -cf - keys aarch64 |
        docker run --rm -i --network none alpine:3.24 sh -ec '
            tar xf -; apk --keys-dir /keys verify /aarch64/*.apk'
)

main() {
    if [[ $# != 1 || -z $1 ]]; then echo 'Usage: bash build.sh NEW-OUTPUT-DIR' >&2; exit 2; fi
    out=$1
    mkdir -- "$out"
    mkdir -- "$out"/{keys,aarch64}
    trap cleanup EXIT
    firmware
    loader
    prepare_kernel
    kernel
    check_export 3
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
