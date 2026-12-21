# Alpine packages for the Radxa ROCK Pi 4B+

From the repository root on x86_64 Linux with Bash, Python 3, GNU tar, Docker and network access:

```bash
bash rockpi4/build.sh "$PWD/board-input"  # Alpine 3.25.1
# Or explicitly select the previous stable branch:
ALPINE_VERSION=3.24.4 bash rockpi4/build.sh "$PWD/board-input-3.24"
```

Use a **new directory** with an existing parent. A full kernel build takes substantial Docker disk space and runs ten compiler jobs. No ARM emulation, local aports clone, signing credentials or device access is needed. The builders receive selected files over stdin, not a mounted checkout. Docker may cache toolchain images; build inputs are downloaded afresh. Alpine images and package mirrors track branch updates, so this is not a bit-for-bit snapshot.

By default (`KERNEL_TRACK=lts`), `linux-rockpi4` matches the **version and pkgrel** of `linux-lts` in the selected release's signed aarch64 stable main index. It never prefers edge. The reviewed releases are [3.25.1](alpine-3.25.lock.json) (default, `7.3.10-r0`) and [3.24.4](alpine.lock.json) (explicit, `6.18.68-r0`). Here `lts` names Alpine's package, not an upstream support guarantee.

The default build produces the following files. The optional 3.24.4 `current` build uses the same kernel APK filename but a different aports commit. Keep their outputs separate.

```text
keys/       # three disposable signers' public keys, original filenames
aarch64/
  linux-rockpi4-7.3.10-r0.apk
  rockpi4b-plus-firmware-1.0.0-r2.apk
  u-boot-rockpi4-2026.07-r2.apk
```

Keep these together as input to a separate image builder. The script verifies signatures against the exported keys, but they establish no external trust. It exports no private keys, repository index, kernel headers, docs, disk image or installer. Discard partial output on failure. Containers are disposable; the exit trap removes the kernel volume, which can contain module signing material. After a forced shutdown, remove any leftover build volume before sharing Docker storage. The firmware APK ships both upstream notices and provenance under `/usr/share/licenses/rockpi4b-plus-firmware/`. Preserve these with the unchanged AP6212A1 firmware, including when embedding it in an image. Review the other components’ notice and corresponding source requirements separately.

## Optional current kernel (3.24.4 only)

Alpine 3.25.1 already supplies `7.3.10-r0` in stable and rejects `current` before querying edge. For RK3399 HEVC decoding on 3.24.4, opt into the separately pinned `current` recipe, `7.3.10-r0`. Only the kernel recipe comes from edge; the toolchain container, firmware, U-Boot and image userspace stay on Alpine 3.24. The package name `linux-lts` in edge does not imply upstream longterm support. Both use the same board configuration, without extra board kernel patches.

```bash
KERNEL_TRACK=current bash rockpi4/build.sh --check 3.24.4
ALPINE_VERSION=3.24.4 KERNEL_TRACK=current bash rockpi4/build.sh "$PWD/board-current"
```

Use a separate input directory and output checkout per track. Direct assembly omits the kernel version from the filename; the release wrapper includes it. Check `kernel_release` and provenance in the manifest. Both signed indexes must match their locks for `current`; review `current.lock.json` and the kernel recipe test baseline separately when edge advances. `--candidate` proposes only the stable lock. The 7.3.9 network trial verified HEVC and silent analog/HDMI PCM on one boot, not standalone installation. Both tracks have shown Bluetooth reset timeouts after idle.

## Release selection

Omit `ALPINE_VERSION` to use the [default lock](alpine-3.25.lock.json). When supplied it must match a reviewed release exactly. Both tracks verify the live `alpine-release` and `linux-lts` records in `vMAJOR.MINOR/main`. Only `current` also checks `linux-lts` in `edge/main` against [its separate lock](current.lock.json). These queries use `apk` with Alpine's aarch64 keys, no cached index and no installed packages. Missing, ambiguous, unauthenticated or changed records stop the build before output creation. The stable branch selects both builder bases, verification and the distfiles mirror. The locks do not freeze entire repositories or Docker images. U-Boot and TF-A remain independently pinned in their APKBUILD.

```bash
# Print verified lock JSON without building (pass the version here OR via ALPINE_VERSION).
bash rockpi4/build.sh --check
bash rockpi4/build.sh --check 3.24.4
bash rockpi4/build.sh --check 3.25.1
# Inspect a proposed refresh without modifying the lock or triggering a build.
python3 rockpi4/resolve.py --candidate 3.25.1
```

For an upgrade, substitute the desired patch release in `--candidate`, save stdout separately and review the diff before replacing the corresponding branch lock. The requested release must still be offered by the stable branch. Review new kernel recipes and update the independent config baseline in `linux-rockpi4/test.sh` only after checking the differences. For image automation, use `version` as `ALPINE_VERSION`, `branch` without `v`, and `linux-lts.version` (including `-rN`) for the runtime APK filename. `linux-lts.commit` identifies the kernel recipe, not the image's aports release tag. Keep the lock outside `board-input`.

## Checks and limits

```bash
bash rockpi4/test.sh --resolve-only  # drift tests + live index; no signing or compilation
bash rockpi4/test.sh                 # integration test below
ALPINE_VERSION=3.24.4 bash rockpi4/test.sh
```

This integration test builds and installs the firmware and loader into disposable roots, checks their contents and signatures, generates the kernel recipe and verifies all sources with `abuild fetch`. It does not compile Linux. The kernel uses the selected Alpine `linux-lts` recipe with the `rockpi4` flavor. `abuild` tries the selected branch's distfiles mirror, then the kernel.org source URLs on download failure. A checksum mismatch stops the build. Compilation runs offline with LLVM. U-Boot and TF-A commits are pinned separately in [their recipe](u-boot-rockpi4/APKBUILD).

The tested board was an RK3399 ROCK Pi 4B+ with an Ampak AP6212 radio (BCM43430, SDIO `02D0:A9A6`). Do not assume the aliases or Bluetooth patch apply to other radio variants. Earlier board bring-up does not validate a fresh kernel or loader. Package tests cannot prove cold boot, DRAM initialization, wireless operation or analog audio. Test with trusted removable media and a recovery path: eMMC U-Boot can start an SD operating system without testing the SD loader. Verify the early boot banner and selected medium separately. The image must supply the 4B+ DTB, early PL330 DMA and [firmware paths](rockpi4b-plus-firmware/README.md). The loader is a passive file; installing its APK does not write boot sectors.
