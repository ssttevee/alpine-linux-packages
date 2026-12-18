# Alpine 3.24 packages for the Radxa ROCK Pi 4B+

From the repository root on x86_64 Linux with Bash, GNU tar, Docker and network access:

```bash
bash rockpi4/build.sh "$PWD/board-input"
```

Use a **new directory** with an existing parent. A full kernel build takes substantial Docker disk space and runs ten compiler jobs. No ARM emulation, local aports clone, signing credentials or device access is needed. The builders receive selected files over stdin, not a mounted checkout. Docker may cache toolchain images; build inputs are downloaded afresh. Alpine's 3.24 image and package mirrors track branch updates, so this is not a bit-for-bit snapshot.

On success the directory contains only:

```text
keys/       # three disposable signers' public keys, original filenames
aarch64/
  linux-rockpi4-6.18.68-r0.apk
  rockpi4b-plus-firmware-1.0.0-r1.apk
  u-boot-rockpi4-2026.07-r1.apk
```

Keep these together as input to a separate image builder. The script verifies signatures against the exported keys, but they establish no external trust. It exports no private keys, repository index, kernel headers, docs, disk image or installer. Discard partial output on failure. Containers are disposable; the exit trap removes the kernel volume, which can contain module signing material. After a forced shutdown, remove any leftover build volume before sharing Docker storage. Check redistribution rights for the proprietary Ampak firmware before distributing any package or image.

## Checks and limits

```bash
bash rockpi4/test.sh
```

This integration test builds and installs the firmware and loader into disposable roots, checks their contents and signatures, generates the kernel recipe and verifies all sources with `abuild fetch`. It does not compile Linux. The kernel uses Alpine's [linux-lts recipe](https://github.com/alpinelinux/aports/tree/7a743fa4d6c109024cf7238a82de6cdea06783ac/main/linux-lts) with the `rockpi4` flavor. `abuild` tries Alpine's v3.24 distfiles mirror, then the kernel.org source URLs on download failure. A checksum mismatch stops the build. Compilation runs offline with LLVM. U-Boot and TF-A commits are pinned separately in [their recipe](u-boot-rockpi4/APKBUILD).

The tested board was an RK3399 ROCK Pi 4B+ with an Ampak AP6212 radio (BCM43430, SDIO `02D0:A9A6`). Do not assume the aliases or Bluetooth patch apply to other radio variants. Earlier board bring-up does not validate a fresh kernel or loader. Package tests cannot prove cold boot, DRAM initialization, wireless operation or analog audio. Test with trusted removable media and a recovery path: eMMC U-Boot can start an SD operating system without testing the SD loader. Verify the early boot banner and selected medium separately. The image must supply the 4B+ DTB, early PL330 DMA and [firmware paths](rockpi4b-plus-firmware/README.md). The loader is a passive file; installing its APK does not write boot sectors.
