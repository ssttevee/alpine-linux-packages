# ROCK Pi 4B+ SD/eMMC bootloader

Build U-Boot v2026.07 and TF-A v2.13.0 from the commits used by the working image. The target is aarch64 even though abuild sees an opaque blob. Install only `/usr/share/u-boot/rock-pi-4-rk3399/u-boot-rockchip.bin`; no hooks update live media. The image builder must place the blob at sector 64 (512-byte sectors), with the first partition at sector 32768 or later. The FIT begins at absolute sector 16384.

Revision 2 uses the upstream 4B+ tree for TPL, SPL and U-Boot. A U-Boot-only include retains the previous LPDDR4 parameters, eMMC capabilities, regulator settings and SPI NOR support. Linux still loads its separate 4B+ DTB. The console remains at 1500000 baud.

As in revision 1, prefer `/boot/rockpi4.scr` on microSD (mmc 1:1), then eMMC (mmc 0:1); use standard bootflow only when neither script is found. The SD card is a trusted boot device, not a secure-boot boundary. On an older loader interrupt autoboot and use `setenv devtype mmc`, `setenv devnum 1`, `setenv distro_bootpart 1`, then `load mmc 1:1 ${scriptaddr} /boot/rockpi4.scr && source ${scriptaddr}`. Do not save these temporary settings.

Revision 2 ignores rather than erases saved MMC environments and EFI variable files. `setenv`, `printenv` and `run` still work in RAM; `saveenv` and `env save` are unavailable. EFI boot entries and boot order changes do not persist across resets. The Rockchip eFuse-based MAC generation remains enabled; a previously saved custom MAC will no longer override it. This is not write protection: scripts and interactive commands can still modify storage.

The 3.25 builder uses Alpine's `dtc` and `py3-libfdt` via U-Boot's external DTC option because SWIG 4.5 cannot compile the bundled Python bindings. The 3.24 builder still uses U-Boot's bundled tools. Neither path changes the pinned U-Boot or TF-A sources.

Local offline build after fetching the two sources (Bash, Docker, curl). Use a new result directory; only the development public key and signed repository leave the container.

```bash
set -eo pipefail
docker build -t rockpi4-uboot-builder:3.25 - < Containerfile
work=$(mktemp -d)
mkdir "$work/distfiles" "$work/result"
(. ./APKBUILD; curl -fsSL "https://codeload.github.com/u-boot/u-boot/tar.gz/$_uboot" -o "$work/distfiles/u-boot-$pkgver.tar.gz"; curl -fsSL "https://codeload.github.com/TrustedFirmware-A/trusted-firmware-a/tar.gz/$_tfa" -o "$work/distfiles/trusted-firmware-a-$_tfaver.tar.gz")
tar cf - APKBUILD test.sh -C "$work" distfiles | docker run --rm -i --cpus=8 --network none \
  --tmpfs /etc/apk/keys:uid=10000,gid=10000,mode=0755 rockpi4-uboot-builder:3.25 sh -ec '
  tar xf -; mkdir -p rockpi4/u-boot-rockpi4; mv APKBUILD rockpi4/u-boot-rockpi4/
  sh test.sh >&2
  mkdir keys; cp .abuild/*.rsa.pub keys/; tar cf - packages keys
' | tar xf - -C "$work/result"
echo "$work/result"
```

The test explicitly runs `abuild check` (automatic checks skip cross-builds), verifies package and index signatures, installs into a temporary root and compares its contents with the build. These checks cannot validate DRAM training, SPL or boot on hardware. Test on removable media with a recovery path before considering eMMC replacement. Do not publish development signatures.
