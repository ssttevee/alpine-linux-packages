# ROCKDATA missing after boot (diskless Alpine 3.25)

**Stop writers. Do not reboot yet.** A writable `/home`, `/root`, `/srv` or
`/data` may be RAM, the wrong disk, or only part of the intended setup.
Rebooting loses RAM changes. Mounting over them hides them, and processes
with old open files or working directories can keep writing underneath.

## 1. Contain the failure and record the live state

Use a trusted maintenance console as root. Disable history before leaving any
shell that might save it under `/root` or `/home`. Work from `/`. Quiesce
applications, scheduled jobs, automatic restarts and user sessions; retain
recovery access. Keep them stopped through recovery. If a process holds the
only copy of an open file, arrange capture before closing it.

```sh
unset HISTFILE
cd /
cat /etc/fstab
cat /proc/self/mountinfo
cat /proc/cmdline /etc/apk/repositories
dmesg
```

Keep the output private. If installed, run `rockpi-config --check` as root.
Only exit **0** means the configured mounts passed live verification. Compare
the selection with what you expected. A nonzero result or missing command
means **unverified**, not an empty partition. `configure-mounts status`
describes configuration, not live mounts. Do not install packages to diagnose
this on the suspect system.

Stock Alpine 3.25 OpenRC (`openrc-0.64.3-r1`, `localmount` start function)
calls `mkmntdirs` when available, then attempts local fstab mounts. With
`critical_mounts` unset it can report a mount error yet return success.
A target directory can exist without a mount; a bind can even point at RAM
if a source directory existed under the RAM `/mnt`. Neither login nor service
status proves persistence. There is no boot guard here.

Do **not** run `mount -a`, restart `localmount`, retry migration, create a
partition, format, run a repair, or empty a directory to satisfy a check.
Do not commit, restore or replace an LBU overlay. LBU saves configuration,
not a continuous backup of ROCKDATA.

## 2. Preserve volatile changes before changing mounts or power

Identify a **separate, trusted backup destination** with sufficient space.
Verify its actual mount and device independently, or use an authenticated
remote destination. Never use a bare directory on the RAM root, `/mnt`, a
selected tree, or either partition of the suspect medium as the destination.

Use fresh private snapshots, not a sync into an existing backup. Save the
live fstab and each potentially changed RAM tree, including hidden files and
any RAM sources under `/mnt`. Record which mount supplied each copy. Avoid
crossing other mounts or following symlinks. Preserve numeric ownership,
modes, links and application metadata. Protect secrets, especially `/root`.
Verify the copies by reading them back and comparing contents and metadata.
If mounts already hide changes, or you cannot get a consistent copy, keep
power stable and seek help inspecting the underlying RAM tree before reboot.

## 3. Establish which medium belongs to this installation

Compare against trusted pre-incident records, not just the current fstab.
On the original boot, `/usr/libexec/rockpi4/media boot` checks the boot
layout if available; `/usr/libexec/rockpi4/media` also checks p2. Neither
authenticates ownership. On a rescue boot the running system's boot device
is **not** evidence of which disk to recover.

- Match the physical medium and recorded card identity, size and partition
  layout. On the original system expect tmpfs `/`, read-only FAT p1, and the
  boot repository and modloop backing file on that same p1. Check sysfs
  parentage and device numbers for p1 and p2. Re-identify after every boot.
- On healthy media use util-linux `blkid -p -o export` with the identified
  p2 device argument. Require ext4, label `ROCKDATA` and the recorded UUID.
  Check uniqueness with `blkid -c /dev/null -t 'UUID=RECORDED_UUID' -o device`
  (substitute the actual UUID). Clones can share all filesystem identifiers.
- The managed fstab uses a literal MMC device path. `# ROCKDATA …` is a
  comment, not a boot-time check. A stale overlay or changed MMC numbering
  can select a different disk. If identity is uncertain, p2 is missing, or
  there are I/O errors, stop normal probing and mounting. Seek imaging or
  recovery assistance; do not recreate p2 or substitute another device.

## 4. Back up the original, then reconcile copies offline

Once volatile data is safe, use independent trusted recovery media that will
not load the suspect overlay or automatically mount the original. Keep the
original offline and write-protected during acquisition. Make and verify an
independent whole-medium image, including partition table, boot FAT, saved
`.apkovl.tar.gz` archives and p2. Keep the master unchanged. Preserve any
other medium that may have received writes separately.

Inspect a working copy of p2 at a fresh, empty, separate mountpoint, not a
live target. For ext4 use `ro,noload,nodev,nosuid,noexec`: `ro` alone may
replay the journal. Skipping replay can expose inconsistent or older data.
If dirty or unreadable, stop and plan recovery on a disposable copy only.

Compare disk trees, any `.rockpi4.*` staging trees, saved RAM snapshots and
known-good backups. Compare content and metadata, not timestamps alone.
Keep conflicts under distinct names for review; do not merge blindly, mirror
with deletion, or assume either side is newer. Build and verify the chosen
result separately. Keep `/root` root:root mode 0700. The [migration helper](MOUNTS.md)
is not a restore or synchronization tool.

## 5. Validate before resuming work

On a separate recovery copy, compare the saved overlay's fstab with the live
capture and expected selection. Resolve the cause before testing: wrong boot
medium, stale overlay, missing source, failed ext4 mount or failed bind.
Keep unrelated fstab entries including p1. The restored RAM `/mnt` must be
empty, with no saved payload in the bind targets. Do not overwrite the
known-good overlay. Test in maintenance conditions with writers disabled,
original media isolated and recovery access available.

After a controlled cold boot, repeat the identity and live checks. Without
the optional package, inspect `/proc/self/mountinfo` directly:

- Field 3 must match the verified p2 `major:minor` from sysfs. Fields 4 and
  5 must be `/ /mnt` for p2 and, for example, `/home /home` for the home
  bind. Check **every** intended target. Reject missing, stacked, unexpected
  nested or RAM mounts.
- Require the same ext4 p2 source after the separator, `rw` on both mount
  and superblock, and `nodev,nosuid` on the mounts. Compare device and inode
  pairs, e.g. `stat -c '%d:%i' /mnt/home /home`; they must match.

Confirm expected files, ownership and permissions against the reconciled
copy. Only then start fresh sessions and applications. Repeat verification
before writes after subsequent boots; a successful check is a snapshot, not
protection against later mount failures.
