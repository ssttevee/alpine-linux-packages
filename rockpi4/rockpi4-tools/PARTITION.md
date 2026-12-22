# Optional data partition

**Back up the entire medium first.** Reflashing a small boot image does not
clear the remaining space. Creating a filesystem there can destroy stale
files or filesystems; it is not a secure erase. Use stable power and keep a
separate bootable recovery medium. Do not swap cards, run automounters,
remount the boot volume, or run other storage jobs during the operation.
The lock only coordinates cooperating tools. Run on the host in the stock
mount namespace, not in a container.

As root, use `rockpi-config` or `/usr/libexec/rockpi4/create-partition plan`.
The backend takes no device argument. Review the medium, sector count and
proposed changes. Only an eligible plan ends with `CONFIRM TOKEN`. If you
intend to destroy any contents of the tail, run
`/usr/libexec/rockpi4/create-partition apply TOKEN`, replacing TOKEN with
just the printed value. Do not pipe the plan into apply. The token is a
confirmation, not a secret. It binds the boot instance, card identity,
geometry, proposed MBR, protected image bytes and last sector, **not** all
unallocated data. Apply repeats discovery and verification. Each full
image check reads 1 GiB and can take a while.

The backend uses the package's `media boot` check (diskless ROCK Pi 4B+,
selected repository, read-only FAT and matching mounted modloop), Alpine
BusyBox including `flock`, util-linux `partx` and `blkid`, and `e2fsprogs`
for `mkfs.ext4`. It accepts only the stock eMMC or SD mapping, 512-byte
logical sectors, DOS bootable type 0x0c p1 at sector 32768 for 2064384
sectors, a tail of at least 128 MiB and at most 4294967295 total sectors.
It checks both standard GPT header positions and rejects extra partitions,
active swap, conflicting mounts, holders and mismatched kernel/device nodes.
These checks do not authenticate the image or prove the tail is blank.

Only the empty p2 slot changes in a validated copy of sector zero. After
writing and reading back that sector, the backend adds only partition 2,
checks its identity and full-tail geometry, and verifies the loader region
and FAT against their pre-write SHA-256 before formatting. It probes for
ext4 `ROCKDATA` and leaves it unmounted. Existing matching, idle p2 is
reported as already provisioned by plan; apply refuses **any** existing p2.
No mount, persistence or boot configuration changes are made.

This is not transactional. If the MBR write, partition notification or
format fails, stop and inspect from recovery media. There is no automatic
rollback, repair, force-format or resume path.

## Offline regression tests

From this directory, for each supported Alpine branch (example: 3.25):

```sh
tar cf - media create-partition test-partition.sh | docker run --rm -i \
  --network none --cap-drop ALL -u 65534 -w /tmp alpine:3.25 \
  sh -ec 'tar xf -; sh test-partition.sh'
```

The test edits disposable copies, uses sparse regular files and a shortened
protected read covering both loader and FAT offsets, and simulates node
metadata, `partx`, `mkfs.ext4` and `blkid`. It does not exercise real kernel
partition handling or filesystem creation. No test path exists in the
installed backend.
