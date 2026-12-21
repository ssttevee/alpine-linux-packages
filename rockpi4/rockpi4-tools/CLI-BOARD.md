# Noninteractive board commands

Run as root. The installed helper is `/usr/libexec/rockpi4/board-cli`.
Use one name per argument and put the mode last. No command prompts,
commits an overlay or reboots. Invalid syntax exits 2; check for a zero
exit before acting on any output.

```text
board-cli storage status|inspect|detach
board-cli storage create|adopt (--dry-run | --confirm TOKEN)
board-cli persistence status|verify
board-cli persistence enable NAME... (--dry-run | --yes)
board-cli interfaces list
board-cli interfaces enable|disable NAME... (--dry-run | --yes)
board-cli interfaces set [NAME...] (--dry-run | --yes)
```

`--dry-run` previews the plan without applying it. `--yes` authorizes a
fresh plan, not a previously saved one. For **create and adopt**, review
the dry run, then supply the exact value following `CONFIRM` to the same
command with `--confirm TOKEN` instead. `--yes` is rejected. A changed
token requires another review. A no-op needs no follow-up.

- `storage status` verifies boot and ROCKDATA identity; missing or ambiguous
  data fails the check. `create` adds and formats a partition on the boot
  medium; back up the whole medium first. An already provisioned partition
  is left alone. See [PARTITION.md](PARTITION.md).
- `inspect` reviews candidate trees read-only. `adopt` is for an unconfigured
  reinstall: check backups, ownership and account IDs before appending to
  RAM fstab. Existing managed mappings skip adoption, **not** proof that all
  disk trees are mapped or live. `detach` only reports offline removal
  requirements; it never removes mappings. See [ADOPTION.md](ADOPTION.md)
  and [DETACH.md](DETACH.md).
- `persistence enable` adds `home`, `root`, `srv` or `data`, preserving
  existing mappings and their order. Stop writers first. Adoption and
  persistence plans check LBU policy before writing. Review `/etc/fstab`,
  commit separately with `lbu`, then reboot. `status` reports configuration;
  run `verify` **before restarting writers** or writes may go to RAM.
  See [MOUNTS.md](MOUNTS.md).
- `interfaces list` shows next-boot selection, not live detection. Enable
  and disable retain unrelated selections. `set` replaces the selection;
  `interfaces set --yes` clears it. Names: `i2c2 i2c7 pwm0 pwm1 spi2`.
  Check physical pins, 3.0 V wiring and conflicts in [INTERFACES.md](INTERFACES.md)
  before authorizing boot-file changes. Reordering alone is a no-op.
