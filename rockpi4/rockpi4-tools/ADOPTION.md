# Adopt existing ROCKDATA after a diskless reinstall

Use this only if the reinstall **preserved the original partition table and p2**. A whole-image write can remove the partition entry. If p2 is missing, the filesystem might need journal recovery, or a configured mount failed, stop and follow [RECOVERY.md](RECOVERY.md). Do not create or format a replacement.

First verify the physical medium, a separate restorable backup and a clean filesystem. Compare `/usr/libexec/rockpi4/media` privately with trusted pre-reinstall records. A unique UUID and plausible geometry do not authenticate the disk. Check numeric user and group mappings, credentials, startup files, ACLs and service expectations offline. Adopting `/root` can restore privileged login and startup files. Never probe untrusted filesystems on a production kernel.

## Review, then opt in

Keep the stock `setup-lbu` row (`UUID=XXXX-XXXX /media/PART vfat noauto,ro 0 0`) if present. The FAT UUID must match the verified boot partition and resolve only to it in an uncached scan. Duplicate rows, aliases and cloned UUIDs block adoption. The row is preserved on apply.

Work as root from `/` in a quiet maintenance boot. Stop writers and automounters, including in other mount namespaces. Keep them stopped through reboot. Do not swap media or edit configuration concurrently. The helper does not check open files or stop services.

```sh
cd /
helper=/usr/libexec/rockpi4/adopt-plan
"$helper"          # read-only candidate list, no token
"$helper" plan     # read-only preview of the exact fstab addition
```

`Candidates: home srv` means **both** `/mnt/home` → `/home` and `/mnt/srv` → `/srv`, with p2 at `/mnt`. There is no partial selection. Review the entire plan, including the device path and UUID. Boot uses the device path, not the UUID comment; MMC numbering must stay stable. For `/data`, verify OpenRC localmount runs `mkmntdirs` at boot.

A successful `plan` ends with `CONFIRM ADOPT-` followed by 16 lowercase hexadecimal digits. Only after review, type the second field in place of `TOKEN`:

```sh
"$helper" apply TOKEN
```

`apply` repeats the read-only probe and recomputes the token from the media record, device number, top-level directory metadata, RAM targets, current fstab and proposed block. This guards against stale plans, not changes deep inside trees. It unmounts the probe, rechecks identity, mounts, configuration and RAM targets, then atomically replaces **RAM `/etc/fstab` only**, preserving its previous lines and mode and appending the managed block. It never creates, copies, merges or replaces data trees, mounts them live, saves an overlay or reboots. Reapplying to an already configured system is refused.

## Before and after reboot

Inspect `/etc/fstab`, `/usr/libexec/rockpi4/configure-mounts status` and `lbu status`. Check that the overlay and packages will not repopulate the empty targets. If satisfied, save with `lbu commit` separately to the verified boot medium. Until saved, reboot discards this change along with other unsaved RAM edits. After reboot, run `/usr/libexec/rockpi4/check-mounts` **before allowing writes**. A writable path alone may still be RAM. If verification fails, keep both copies intact and use [RECOVERY.md](RECOVERY.md).

## Refusals and limits

Only `home`, `root`, `srv`, `data` and an empty `lost+found` are recognized at the filesystem root. At least one supported data directory must exist. Unknown entries, symlinks at these paths, unsafe ownership or modes, a populated RAM `/mnt` or any nonempty RAM destination (including hidden files) block the entire operation. Directories must be root:root without special bits or group/other write permissions; both copies of `/root` must be 0700. Only `/data` may be absent on the RAM side. Reconcile differences offline; do not delete files or weaken permissions to pass. [New-tree migration](MOUNTS.md) is not an overwrite tool.

The helper shares the migration lock, refuses conflicting mounts and unsupported fstab entries, and requests ext4 `ro,noload,nodev,nosuid,noexec` at a fresh probe under `/run/rockpi4-mounts`. It checks mount identity, restrictions and both read-only flags. Read-only alone could replay the journal. Skipping replay can show stale or inconsistent data; this is not a health check. Candidate contents are not listed or compared. On any error stop and inspect fstab and mount state before retrying. If cleanup failed, inspect the lock and mountinfo; never recursively remove the probe.

`sh test-adopt.sh` uses regular-file fixtures, simulated media/mount/umount and the relocated `configure-mounts status` reader, not real storage, journal recovery or a reboot.
