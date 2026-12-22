#!/bin/sh
# Run inside disposable Alpine only (see README.md).
set -eu
[ -f /.dockerenv ] || { echo 'Run in disposable Docker only' >&2; exit 1; }
pkg=rockpi4b-plus-firmware
[ -f APKBUILD ] || { echo "Missing $pkg APKBUILD" >&2; exit 1; }
apk add --no-cache -q abuild zstd
adduser -D builder
addgroup builder abuild
port=/home/builder/rockpi4/$pkg
mkdir -p "$port"
install -m644 APKBUILD LICENSE.rockchip LICENSE.rkwifibt NOTICE "$port/"
chown -R builder /home/builder/rockpi4
export ABUILD_USERDIR=/home/builder/.abuild REPODEST=/home/builder/packages
su builder -c 'abuild-keygen -anq'
cp /home/builder/.abuild/*.pub /etc/apk/keys/
cd "$port"
su builder -c '
	set -e
	export CHOST=aarch64-alpine-linux-musl CBUILDROOT=$HOME/sysroot
	mkdir -p "$CBUILDROOT"
	apk --usermode --root "$CBUILDROOT" --initdb --arch aarch64 --no-network --no-scripts add
	abuild -d
'
repo=/home/builder/packages/rockpi4
apk verify "$repo/aarch64"/*.apk
mkdir -p /guest/etc/apk/keys
cp -L /usr/share/apk/keys/aarch64/* /home/builder/.abuild/*.pub /guest/etc/apk/keys/
cp /etc/apk/repositories /guest/etc/apk/
apk --root /guest --arch aarch64 --initdb --no-cache --no-scripts -X "$repo" add "$pkg"
apk --root /guest info -e linux-firmware-brcm linux-firmware-cypress
licenses=/guest/usr/share/licenses/$pkg
sha256sum -c - <<EOF
2aad9af50e92c097c73848f457ed46ba38a52467b03b2ecd7bcbcb81db581ebe  $licenses/LICENSE.rockchip
ec1dabfa95bf2e8f0de4311a9ceacfd841c45a772bf7eab3aa4c121284616df2  $licenses/LICENSE.rkwifibt
EOF
cmp NOTICE "$licenses/NOTICE"
grep -Fq 'e405bd94103430107f60083f71de4b8c1e2ac3fc54ecd7935f128bc22534aa60' "$licenses/NOTICE"
apk --root /guest info --license "$pkg" | grep -Fx 'custom:Rockchip'
apk --root /guest info -e "$pkg=1.0.0-r2"
cd /guest/lib/firmware/brcm
base=brcmfmac43430-sdio
board=$base.radxa,rockpi4b-plus
[ "$(readlink "$board.bin.zst")" = "$base.bin.zst" ]
[ "$(readlink "$board.txt.zst")" = "$base.AP6212.txt.zst" ]
# Mirror update-kernel -e: installation must follow the entire symlink chain.
for file in "$board.bin" "$board.txt" "$base.clm_blob" BCM43430A1.hcd; do
	install -pD "$file.zst" "/modloop/modules/firmware/brcm/$file.zst"
	[ ! -L "/modloop/modules/firmware/brcm/$file.zst" ]
	zstd -dq "/modloop/modules/firmware/brcm/$file.zst" -o "/$file"
done
cd /
sha512sum -c - <<EOF
c057536953ef470cce6a326b0c836acb99ccdda284e695cd9c8efb1a3042f187a002c1d67f1689c05521605a74657dc42602f8e261de2f92d790c88e648bb692  $board.bin
2768d554ff2638a459cf0a72183d944f30e468b0ed0bf6a5f9302f67766c87f05d71767fa17a5de3ff72d5f7a71888a55900ebd33e4ee35eb54ad3b89881afb6  $board.txt
becdd7d5a4414ab12df15aad3c60bd7719b92d9f14e52835d016abab4450b602bd85d57c08549bbce6184a76b2efc020865bb5826e3459f7473e99507cbaf09d  $base.clm_blob
355c940b4fd597101c332207678fd28154d7e7a90cb374b1fdf230d2061bf979af0209c5a423fca8d23ddb3d95abec741e7dd651da7f0aaa97459ed4fe4d2355  BCM43430A1.hcd
1ed71a22b5757439437688c185dd1a7234bd7794873524012ef8cc49f05c8b70fade76a3a656ece5c75f485e6c5bba85eff8cf73968c3ffa17f9bd29002c3b14  guest/lib/firmware/brcm/BCM43430A1.radxa,rockpi4b-plus.hcd
EOF
