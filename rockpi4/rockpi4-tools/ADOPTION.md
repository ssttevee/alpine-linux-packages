# Review an existing ROCKDATA after reinstall

Use only after a diskless reinstall that **preserved the original partition table and p2**. A whole-image write can remove the partition entry. If p2 is missing, the medium is suspect, or a configured mount failed, stop and follow [RECOVERY.md](RECOVERY.md). Do not create or format a replacement.

Before probing, verify the physical medium and compare `/usr/libexec/rockpi4/media` privately with trusted pre-reinstall records. A unique UUID and the expected geometry do not authenticate the disk. Have a verified independent backup. Work from `/` as root in a quiet maintenance boot, with writers and automounters stopped, no other mount namespaces using the device and no media changes. Do not mount untrusted filesystems on a production kernel.

```sh
/usr/libexec/rockpi4/adopt-plan
```

There are **no arguments, confirmation token or apply operation**. Exit 0 lists only supported candidates. For example, `Candidates: home srv` means review `/mnt/home` → `/home` and `/mnt/srv` → `/srv` as possible future binds with p2 at `/mnt`. Nothing is configured or made persistent. A nonzero result means no plan; do not delete files or weaken permissions to pass.

The helper rechecks the sibling `media` record, refuses existing p2 mounts, conflicting targets, unsupported fstab entries and a populated RAM `/mnt`. It shares the migration lock and uses a fresh probe beneath `/run/rockpi4-mounts`, not a live target. It requests ext4 `ro,noload,nodev,nosuid,noexec` and checks mount identity, restrictions and both read-only flags. Read-only alone could replay the journal. Skipping replay can show stale or inconsistent data; this is not a filesystem health check. If cleanup fails, keep writers stopped and inspect mountinfo and the lock before further action. Never recursively remove the probe.

Only `home`, `root`, `srv`, `data` and an empty `lost+found` are recognized at the filesystem root. Unknown entries, symlinks, unsafe ownership or modes and nonempty RAM destinations block the whole plan. Directories must be root:root without special bits or group/other write permissions; both copies of `/root` must be 0700. Only `/data` may be absent on the RAM side; it requires OpenRC `mkmntdirs`. No candidate contents are listed or compared.

Review backups and reconcile conflicts offline, including numeric user/group mappings, credentials, startup files, ACLs and service expectations. Never use [new-tree migration](MOUNTS.md) to overwrite existing directories. The review does not change fstab, save an LBU overlay, check running processes or prove a future boot. Verify any independently restored configuration and live mounts before allowing writes.

`sh test-adopt.sh` exercises relocated regular-file fixtures with mock media, mount and umount, not real storage or journal behavior.
