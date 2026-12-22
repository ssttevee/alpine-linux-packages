# ROCK Pi 4B Plus firmware (Alpine 3.24 and 3.25)

The APK adds two relative Wi-Fi aliases and the board-specific Ampak patch under `/lib/firmware/brcm`, alongside Alpine's firmware. The generic Bluetooth fallback is not the working board patch. Check redistribution rights for the proprietary HCD before publishing.

`/usr/share/licenses/rockpi4b-plus-firmware/` contains the unmodified Rockchip binary terms, the Radxa repository notice and a `NOTICE` documenting the HCD's provenance and the limits of the licensing evidence. Keep all three separately accessible with any image containing the patch; copying firmware into the modloop or initramfs does not include these files.

## Diskless images

Add these arguments to `update-kernel` (the `-e` paths are relative to `/lib/firmware` and must include `.zst` for compressed files):

```sh
-p rockpi4b-plus-firmware \
-e brcm/brcmfmac43430-sdio.radxa,rockpi4b-plus.bin.zst \
-e brcm/brcmfmac43430-sdio.radxa,rockpi4b-plus.txt.zst \
-e brcm/brcmfmac43430-sdio.clm_blob.zst \
-e brcm/BCM43430A1.radxa,rockpi4b-plus.hcd
```

Alpine 3.24 copies these paths with `install -pD`, following symlinks. The kernel needs Zstandard firmware support. For built-in Bluetooth probing before modloop mounts, include these root-relative paths in the **builder's** `/etc/mkinitfs/mkinitfs.conf` (merge with existing entries):

```sh
custom_files="
lib/firmware/brcm/BCM43430A1.radxa,rockpi4b-plus.hcd
lib/firmware/brcm/BCM43430A1.hcd.zst"
```

## Disposable integration test

Run from this directory. Only the recipe, local sources and test enter Docker; signing keys and outputs are discarded.

```sh
for branch in 3.24 3.25; do
    tar cf - APKBUILD LICENSE.rockchip LICENSE.rkwifibt NOTICE test.sh |
        docker run --rm -i "alpine:$branch" sh -ec 'mkdir /test; cd /test; tar xf -; sh test.sh' || exit 1
done
```

The test builds for aarch64, verifies the APK, installs through the signed index with official dependencies, checks the installed license metadata and notices, and compares the five payloads to the original SHA-512 values. It exercises the modloop copy operation, not image generation or hardware.
