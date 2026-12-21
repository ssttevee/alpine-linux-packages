# Diskless Alpine commands

Use `rockpi-config lbu status` for an advisory comparison and `rockpi-config apk-cache status` to check the cache link and directory on the verified boot partition. An unconfigured cache is a valid status report. A failed `lbu status` exits nonzero on its own, but does not veto an explicit commit. A clean comparison does not mean there is nothing to save.

Preview each change; replace the final `--dry-run` with `--yes` only after reviewing it:

```sh
rockpi-config lbu setup --dry-run
rockpi-config apk-cache setup --dry-run
rockpi-config lbu commit --dry-run
```

Setup rechecks boot identity, skips an already configured target and checks the result. LBU setup sets `LBU_MEDIA` and may add a boot entry to `/etc/fstab`. APK cache setup may remount boot storage and replace `/etc/apk/cache` with a link to its `cache` directory. Neither downloads packages nor commits. Keep the boot repository and exact additional URLs in `/etc/apk/repositories`; `apk -X` is temporary. Run `apk cache download`, review and commit separately, then verify with `apk info -e` after reboot.

LBU setup requires a regular, non-symlink `/etc/fstab`. It checks the boot mount before reporting an existing configuration, immediately before setup and again afterward. Exactly one active `vfat` row must result for `/media/PART`, sourced from `/dev/PART` or the verified `UUID=XXXX-XXXX`. For a UUID row or a missing row (stock `setup-lbu` prefers UUID), an uncached `blkid` probe must report one nonzero FAT UUID on the actual boot partition and an uncached system scan must resolve it to that device alone. Cloned media can share a UUID. Resolve conflicts before retrying; setup does not repair existing entries. Even a commented row with the mount point in field two and a third field can suppress stock insertion. A failed post-check can leave changes behind; inspect both files before committing.

Commit saves the full overlay, not just the displayed changes. It rechecks policy, boot partition, hostname and fstab, then verifies gzip integrity and compares archived `etc/fstab` with the unchanged live file. This does not verify every archived file or prove mounts will come up. On failure inspect the medium and archive before rebooting; a write may already have occurred. Verify live mounts before starting writers.

LBU setup also refuses noncanonical absolute mount points anywhere in active fstab rows, including repeated or trailing slashes (except `/`), dot components and backslash escapes. Review these manually rather than letting an alias hide a conflicting boot entry.

## Shared backend

Install `alpine-cli` alongside `media` in `/usr/libexec/rockpi4`. Forward the two command groups unchanged. Exit codes: 0 success, 1 operational failure or policy refusal, 2 usage. No dialog or input is required. For mount planning and again before apply, invoke `"$helpers/alpine-cli" policy "$@"` with separate selected tree names (`home`, `root`, `srv`, `data`); for adoption pass all four. With no trees only exclusions affecting `/etc/fstab` are checked. With trees also reject includes for them and `/mnt`. Display stderr on refusal.

For menu reuse, route status through `report`. For changes, show the backend dry run and require the existing typed SETUP or COMMIT confirmation. Preserve the menu's snapshot across the prompt: compare `media boot` again and, for commit, compare hostname and the regular non-symlink fstab digest. Cancel on drift or failed review. Then invoke the same operation with `--yes`. Separate invocations do not share a snapshot. In menu tests redirect `base=` to the fixture root and `helpers=` to the mock helper directory in a copy of `alpine-cli`; put mocked stock commands under the fixture's `bin/` and simulate setup postconditions.

## Noninteractive audit

Inspected packaged `alpine-conf` 3.22.0-r0 (Alpine 3.24) and 3.23.0-r0 (3.25) in disposable x86_64 containers. Both setup scripts were identical across versions. Explicit `setup-lbu PART` returns before the selection loop; `setup-apkcache /media/PART/cache` bypasses its zero-argument prompt. `lbu` changed file-list generation, not these prompt paths. Encryption can prompt via OpenSSL; conflicting overlays fail without `-d`. Never supply `-d`, `-e` or use `lbu commit -n` for previews: even the latter can remount and prune backups. Status itself packages files in temporary storage. Reject custom package hooks, legacy package-list cleanup and non-stock shell configuration. Only comments, blank lines and simple unquoted `DEFAULT_CIPHER`, `LBU_MEDIA`, numeric `BACKUP_LIMIT` assignments are supported. Standard input is `/dev/null`. This assumes trusted stock programs, configuration and boot media.

`sh test-alpine-cli.sh` uses fixture paths, mocked media/hostname/stock programs and actual gzip, tar and comparison tools. In disposable Alpine 3.24 and 3.25 containers with `alpine-conf` installed, also run `sh test-alpine-cli.sh --stock` and `sh test-menu.sh`. The stock variant runs packaged `setup-lbu` with its `ROOT` pointed at fixture files, including `proc/mounts`; `blkid` and media identity remain simulated. Invalid output is injected by the mock. These tests are not hardware qualification.
