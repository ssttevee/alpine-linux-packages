# Reviewing a return to RAM

`/usr/libexec/rockpi4/detach-plan` takes no arguments. It reports **all** managed mappings; it cannot disable them. Exit 0 means the inventory completed, not permission to detach. A nonzero exit means the inventory is unreliable. Neither result authorizes a reboot. There is no apply mode, confirmation token, mount operation, scratch file, copy, deletion, fstab edit or LBU commit.

## Before inspection

The original fstab may include a stock `setup-lbu` row (`UUID=XXXX-XXXX /media/PART vfat noauto,ro 0 0`). The FAT UUID must match the verified boot partition and resolve only to it in an uncached scan. Duplicate rows, aliases and cloned UUIDs block review.

1. Stop services, sessions and other writers. **Preserve volatile changes before rebooting**: a missing bind may have sent writes to RAM. If mounts are active, use `check-mounts` to record their identity. Keep distinct backups of visible data, RAM-only changes, boot configuration and the saved apkovl. Don't unmount a live system to satisfy this check.
2. Use a trusted single-user diskless maintenance environment with the intended overlay restored but before `localmount` starts. Work from `/` with shell history off. No concurrent administration, other mount namespaces or background writers. Verify the boot medium and unique ROCKDATA with `configure-mounts status`. Compare its p2 device and UUID with independent records. If uncertain, stop and use independent recovery media.
3. The planner needs the original managed fstab, exposed RAM directories and the verified **clean** ext4 p2 already mounted once at a previously empty `/mnt`, with `ro,noload,nodev,nosuid,noexec`. Check `/proc/self/mountinfo` for a read-only superblock and `norecovery` or `noload`. Plain `ro` alone can replay the journal. If the device was dirty, image it first and recover on a separate copy; the no-replay view may be stale or inconsistent. Never mount over a populated `/mnt`.
4. Run `detach-plan` as root. It checks media, selection, mount topology and lock before and after inspection. Live binds, nested mounts, extra p2 aliases, unexpected fstab entries, unsafe permissions, symlinked targets and missing trees block review. Both root directories must be root:root 0700. An absent RAM `/data` is reported, not created. Do not weaken permissions, empty directories or remove a lock to force a pass.

## Resolve each mapping independently

- **Populated on disk:** removing the bind hides that data from the usual path. Choose a verified durable replacement or explicitly accept volatile storage. A RAM copy disappears on reboot; LBU is not continuous storage.
- **Populated in RAM:** old files, login keys or service state could reappear. Preserve separately, even if the disk side is empty. Compare both backups and the restored overlay offline, including hidden files, hashes, ownership, modes, links and application metadata. Resolve disagreements individually; never merge automatically. Check numeric accounts and access to a recovery console, especially for `/root`.
- **Empty or absent:** this is a shallow observation, not a content comparison, proof of quiescence or prediction of the next boot. Check package-created defaults and service requirements. Without the fstab entry OpenRC may no longer create `/data`.

Test restoration to independent storage with enough space and inodes. On a disposable clone only, review the proposed fstab and saved overlay together. Keep the managed selection and remaining bind lines in sync, preserving their order, p2 identity, parent mount and unrelated entries. If retiring the last bind, first check all other `/mnt` consumers before retiring the entire block. Keep populated trees out of LBU. Disconnect originals to avoid duplicate UUIDs. Cold-boot the clone with writers stopped; verify remaining binds, intended RAM paths, credentials and restored contents before enabling services. If any check fails, preserve new RAM changes and revert to the known-good medium and matching overlay. Keep ROCKDATA and all backups intact. See [mount boundaries](MOUNTS.md) and [recovery](RECOVERY.md).

`sh test-detach.sh` exercises relocated scripts with real status parsing, simulated media and filesystem tables, not hardware, journal recovery or a boot test.
