# Diskless directory persistence

On a ROCK Pi 4B+ running Alpine 3.25.1 from eMMC, the corrected backend migrated test files from `/home` and `/data` to an existing ROCKDATA partition. Stock `setup-lbu` and `lbu commit` saved the mount configuration on p1 after the temporary tools package was removed. Two offline cold boots verified tmpfs `/`, read-only boot FAT, matching ext4 mount roots and file identities. Writes after the first boot survived the second without another commit; the saved overlay hash did not change. This was a backend test, not an end-to-end menu test. It did not exercise `/root`, `/srv`, partition creation or mount failures.

A separate extension test on the same board added `/root` and `/srv`. The existing `/home` and `/data` trees were empty and matched their underlying RAM directories; all binds and the data partition were unmounted before planning. The maintenance shell ran from `/` with history disabled. The helper copied test files and preserved the boot partition entry appended by `setup-lbu`. After removing the temporary APK and committing once, two offline cold boots verified all four ext4 bind roots, matching device and inode numbers, root:root mode 0700 on `/root`, and all 29 packages. Direct writes to all four directories survived the second boot without another commit. This does not establish safe extension when existing trees differ. Never empty a populated directory just to pass the check.

Use the installed `/usr/libexec/rockpi4/configure-mounts` as root, from `/`, on a trusted single-user maintenance boot. Back up both filesystems first. Stop writers and user sessions, including shells in the selected trees, and keep them stopped until reboot. Do not run concurrently with storage changes, package installs or LBU. This is an initial migration, not a synchronizer.

```sh
cd /
cmd=/usr/libexec/rockpi4/configure-mounts
"$cmd" status
"$cmd" plan home srv
# Read the entire preview, then substitute the token from its last line:
"$cmd" apply TOKEN home srv
```

- `status` reports the verified medium and **configured** selection in RAM, not whether mounts succeeded. The separate sibling `media` must verify the boot medium and its unique ROCKDATA ext4 p2. No partitioning, formatting or automatic adoption of old data.
- Specify the complete desired selection in the same order on both calls. Supported: `home`, `root`, `srv`, `data`. Whole `/var`, `var/lib` and `var/log` are refused: service state, APK databases and logging need a separate, proven offline migration. Omitting a previously selected name is refused. An unchanged set is a no-op without a token. To disable, first reconcile and back up the persistent and RAM trees offline; never simply drop a bind over a stale underlying tree.
- The helper reserves the existing **empty** `/mnt` for p2. `plan` transiently mounts it read-only with `noload` (no journal replay), checks for conflicts and unmounts. It writes scratch state under `/run`, not to p2 or fstab. Only a successful eligible preview ends with `CONFIRM MOUNT-…`. The token checks the media record, proposed entries, fstab bytes and source inventories; it is not authorization. Use only clean, trusted media; an RW mount can replay a pending journal.
- `apply` repeats preflight, verifies the token and media, then stages new trees in a private directory on p2. It verifies file bytes, modes, numeric owners/groups and symlink targets, publishes without overwriting, unmounts, checks sources again and atomically replaces the RAM `/etc/fstab`. Original RAM trees are not removed or mounted over. `/root` must be **root:root 0700** on both sides, including when extending an existing selection. Unsafe permissions are refused, not repaired. Existing unrelated contents of p2 become accessible under `/mnt`; check their permissions. No encryption is provided.
- The helper replaces only its exact managed block. Unrelated lines before and after it (including p1 entries appended by `setup-lbu`) stay in order. Duplicate absolute mount targets, competing sources or paths, duplicate markers and edited or old UUID-based blocks require offline review.

## Boot is best effort

The block mounts the verified boot disk's `/dev/mmcblk0p2` or `/dev/mmcblk1p2` at `/mnt` with `nodev,nosuid 0 0`, then binds `/mnt/home` to `/home`, etc. The UUID is a comment for later checks, **not** a boot selector. This avoids looking up a clone by UUID and requests no automatic fsck. Check the filesystem offline as needed. Boot does not repeat the identity checks: MMC renumbering, replacement media or a copied overlay can still cause writes (including journal replay) to the wrong disk. Do not reuse this configuration across media or change the storage layout without offline revalidation.

**Before reboot:** review `/etc/fstab`, `lbu status`, the LBU target and archive policy. Keep the underlying RAM `/mnt` completely empty, including in the restored overlay. The helper checks it around temporary mounts and before publishing fstab. If p2 fails at boot, mount may still attempt binds; any matching RAM subdirectory could become a false source. Never include `/mnt` contents or populated bind trees in LBU. Keep empty targets on the reconstructed root, with `/root` private. For `/data`, apply creates a missing directory in RAM; stock Alpine OpenRC `localmount` calls `/sbin/mkmntdirs` before mounting to recreate missing targets from fstab. The helper checks for this executable; verify boot ordering independently. If uncertain, do not commit. Otherwise run `lbu commit` separately and verify the saved overlay. Do not run `mount -a` over live trees.

After a controlled cold boot, verify p2 against p1, check its UUID and inspect `/proc/self/mountinfo` for the same device number and correct bind roots, then verify contents before enabling writers. Missing mounts can silently leave writes in RAM. Keep independent recovery media. No boot guard or background service is installed.

## Boundaries and recovery

New destinations must be absent, even if apparently empty. An extension requires p2 and every target unmounted, with existing selections still identical on both sides. Existing mounts, nested mounts, active paths detected via procfs, unsupported fstab aliases, modified managed blocks, unsafe directory ownership/permissions, special files and multiply linked regular files can block migration. Use ordinary local paths and a newline-terminated regular fstab. Do not use ACLs, capabilities, xattrs, sparse-file or hard-link semantics, alternate namespaces, hidden procfs, symlink aliases in fstab, or untrusted concurrent users. The checks cannot freeze writers, discover all aliases, or prevent a future boot overlay from obscuring new data. Large trees require time, RAM for inventories and sufficient free space on p2.

There is no transaction across filesystems. A failed or interrupted write may leave `/mnt` mounted, `/run/rockpi4-mounts`, a RAM `/data` directory, `.rockpi4.*` staging directories or complete trees on p2. Do not commit or retry blindly. Inspect mounts and both copies offline, back them up and reconcile manually. No automatic deletion or reverse migration is attempted.

`sh test-mounts.sh` relocates a private script copy and uses ordinary files, fake media, procfs/sysfs fixtures and mock mount/umount. It tests copying and fstab changes, not actual ext4, hardware, OpenRC mount ordering, LBU restore or cold boots.
