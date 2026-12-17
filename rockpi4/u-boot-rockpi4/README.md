# ROCK Pi 4B+ SD/eMMC bootloader

Build U-Boot v2026.07 and TF-A v2.13.0 from the commits used by the working image. The target is aarch64 even though abuild sees an opaque blob. Install only `/usr/share/u-boot/rock-pi-4-rk3399/u-boot-rockchip.bin`; no hooks update live media. The image builder must place the blob at sector 64 (512-byte sectors), with the first partition at sector 32768 or later. The FIT begins at absolute sector 16384. U-Boot keeps the upstream 4A control DT and points Linux to the external 4B+ DTB.

Local offline build after fetching the two sources (Bash, Docker, curl). Use a new result directory; only the development public key and signed repository leave the container.

```bash
set -eo pipefail
docker build -t local/rocklab-uboot:3.24 - < Containerfile
work=$(mktemp -d)
mkdir "$work/distfiles" "$work/result"
(. ./APKBUILD; curl -fsSL "https://codeload.github.com/u-boot/u-boot/tar.gz/$_uboot" -o "$work/distfiles/u-boot-$pkgver.tar.gz"; curl -fsSL "https://codeload.github.com/TrustedFirmware-A/trusted-firmware-a/tar.gz/$_tfa" -o "$work/distfiles/trusted-firmware-a-$_tfaver.tar.gz")
tar cf - APKBUILD test.sh -C "$work" distfiles | docker run --rm -i --cpus=8 --network none \
  --tmpfs /etc/apk/keys:uid=10000,gid=10000,mode=0755 local/rocklab-uboot:3.24 sh -ec '
  tar xf -; mkdir -p rockpi4/u-boot-rockpi4; mv APKBUILD rockpi4/u-boot-rockpi4/
  sh test.sh >&2
  mkdir keys; cp .abuild/*.rsa.pub keys/; tar cf - packages keys
' | tar xf - -C "$work/result"
echo "$work/result"
```

The test explicitly runs `abuild check` (automatic checks skip cross-builds), verifies package and index signatures, installs into a temporary root and compares its contents with the build. These checks cannot validate DRAM training, SPL or boot on hardware. Test on removable media with a recovery path before considering eMMC replacement. Do not publish development signatures.
