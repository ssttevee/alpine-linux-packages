# Supervised SD → eMMC installation (ROCK Pi 4B+)

This replaces the system, **not** an upgrade, backup or migration. Use a known-good, freshly flashed 1 GiB board image on a recovery SD. Boot it read-only, run `rockpi-config` as root and choose the eMMC installer. The interactive helper takes no arguments. Do not add files to the card or commit settings to it. If needed, install the tools into RAM from the trusted offline package set. Only the SD repository and SD modloop may be active; a network repository in `/etc/apk/repositories` also fails preflight.

1. **Before starting**, make and verify an external backup of everything you need from eMMC, including boot files and configuration. Keep recovery media and a working console. Record the intended physical target's complete CID independently. Use stable power and exclusive access: no concurrent storage jobs, other users, automounts, swap, card changes or interruptions.
2. Obtain the **raw SHA256** from an independently authenticated release or compute it on a trusted workstation from the exact authenticated artifact. For example, in Bash, run `set -o pipefail; gzip -dc -- "$image" | sha256sum` and use the first field **only if the pipeline succeeded**. Enter 64 lowercase hex digits. Never substitute the compressed checksum, a digest read from the inserted card or one generated on an untrusted board. The installer cannot establish provenance for you.
3. The check-only pass verifies the SD image against that digest. Review SD `/dev/mmcblk1`, eMMC `/dev/mmcblk0`, capacity and identities. Stop on any discrepancy. By default the installer blocks existing p2 or later partitions, even unmounted. For an eligible multi-partition GPT the dialog shows a scrollable layout. Review **every** partition before continuing. Do not remove entries to bypass a refusal. Data may exist even without entries.
4. Confirm backup and recovery readiness. The first **1 GiB of the eMMC user area**, including the bootloader and partition table, will be overwritten. All old data may become inaccessible, including data beyond this range. This is not a secure erase. The SD image, not your live RAM state, is copied. There is no automatic backup or rollback.
5. To destroy a reviewed multi-partition layout, type `ERASE EXISTING` when prompted. For any validated paired GPT, separately type `CLEAR GPT` to authorize zeroing the final **33 sectors** outside the image after image readback. The prompt shows the exact LBA range. This destroys the backup partition table; declining cancels the entire installation. Unsupported or inconsistent GPTs are refused. Finally type the full eMMC CID to start. Cancellation before this point requests no write.
6. **Do not interrupt.** Wait for `READBACK VERIFIED` and, if applicable, confirmation of backup GPT clearance. On error, lost console or missing completion evidence, assume unknown or partial state. Keep power and SD in place, establish whether a writer is still running, and investigate before recovery. Do not reboot or retry automatically. Successful readback is not a boot test. For a separate standalone test, shut down manually, remove SD only after power-off, then power on.

## Noninteractive use as root

With no arguments `/usr/libexec/rockpi4/installer` opens the same dialog as the menu. With arguments it never prompts. Use the same backup, power, recovery and exclusive-access precautions above. Start with the read-only check:

```sh
/usr/libexec/rockpi4/installer check "$SHA"
```

Review both card identities, capacity, verified raw digest and any backup GPT range. Compare the target against your independently recorded eMMC CID (32 lowercase hex digits, not all zeros). Do not automatically feed the reported CID back into the installer. **The following command authorizes an immediate overwrite**, with no final prompt:

```sh
/usr/libexec/rockpi4/installer write "$SHA" "$CID" --backup-confirmed
```

`--backup-confirmed` asserts you have verified the external backup and are ready for recovery; it does not create a backup. Only if the check shows a backup GPT and you separately authorize destroying it, append `--clear-backup-gpt` at the end. Missing or unnecessary GPT approval blocks installation. `write` always repeats preflight. The argument order is fixed; `--yes` is never accepted.

CLI status: **0** for a successful check or verified write, **1** for refusal or operational failure, **2** for invalid arguments. Results go to stdout and errors to stderr. Require both status 0 and the expected completion evidence; never treat a successful check as a write. The interactive dialog also returns 0 on cancellation.

### Replacing a multi-partition GPT

Use this exception only to discard **all** existing partitions, including factory or persistence data. It requires a validated primary and backup GPT with at least two used entries and a protective MBR. Extended or hybrid MBRs, stale unused slots and disagreement between raw entries and kernel partitions are refused. This is not a way to preserve p2.

```sh
/usr/libexec/rockpi4/installer check "$SHA" --erase-existing
```

Review each `pN start=… sectors=…` row (start LBA and length in 512-byte sectors), identities and backup GPT range. Record the 64 lowercase hex digits after `LAYOUT_SHA256=` only for the reviewed target. The token binds the eMMC CID, sector count, trusted image SHA256 and exact bytes of the first 34 and final 33 sectors, not partition contents. Do not automatically pass a freshly generated token to `write`. To recheck without writing:

```sh
/usr/libexec/rockpi4/installer check "$SHA" --erase-existing "$LAYOUT_SHA256"
```

Only after verifying backups and separately approving destruction of the backup GPT, **write immediately** with:

```sh
/usr/libexec/rockpi4/installer write "$SHA" "$CID" --backup-confirmed \
    --erase-existing "$LAYOUT_SHA256" --clear-backup-gpt
```

Both approvals are mandatory for this layout. If the token no longer matches, stop and investigate before reviewing a new layout.

## Boundaries and verification

Both interfaces invoke `/usr/libexec/rockpi4/install-emmc.sh` unchanged, first check-only and then once with the approved arguments for a write. Do not invoke the writer directly: the additional p2 policy and approvals are in `installer`. The writer locks each invocation separately. The installer rechecks active media, identities, capacity and partition slots immediately before invoking it, but these checks are not atomic with the write. The running SD environment cannot prove which medium supplied early firmware. Use a trusted single-user system. Neither a damaged partition history nor raw data outside recognized tables can be ruled out. No reboot, partition creation, service changes or persistence action follows installation.

`test-installer.sh` uses scripted dialog, media and writer substitutes and regular-file fixtures. Run via the package's isolated test harness. These tests cover argument selection, refusals, cancellation, changed media and completion checks, not real dialog rendering, device I/O, GPT validation, recovery or boot.
