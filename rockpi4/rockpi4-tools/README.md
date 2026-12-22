# rockpi4-tools — optional diskless setup preview

`rockpi-config` is a terminal menu for the Radxa ROCK Pi 4B+ diskless image. `rockpi-info` prints a read-only inventory; detection does not prove a peripheral works. Neither command runs automatically. This package replaces the earlier 0.1 staging wrapper, not Alpine's package manager. No build toolchain, kernel management or boot-time service is installed by this package.

## Build and install

From this directory, with Docker and network access, run `sh test.sh /path/to/new-output` (set `ALPINE_VERSION=3.24.4` for the older branch). The tests run in disposable containers. The export contains a signed noarch package in `aarch64/` and its disposable signer's public key in `keys/`. No private keys are exported. The source is not part of the default boot image.

On a matching Alpine host with the main repository available, authenticate the exported public key independently before trusting it. Verify the package with `apk verify` using the trusted keys and install the exact local APK with `apk add /absolute/path/to/package.apk`. Keep the APK and its public key. On fresh diskless Alpine without a cache, APK refuses a local package by default. Either set up caching first, or for a temporary session use `apk add --force-non-repository /absolute/path/to/package.apk` with a verified signing key. This allows a nonpersistent install, not an untrusted signature. Ensure the main repository is available for dependencies. Before committing a diskless installation, verify the local APK and its dependencies are cached and the signing key is included in the saved configuration. Diskless installs are temporary until both the package cache and local configuration have been saved and verified. Do not rely on the menu being available for recovery.

## Non-interactive commands (0.5.0)

Run `rockpi-config` without arguments for the menu. Use `rockpi-config --help` for the command list. Commands do not drive `dialog` or consume interactive answers. The public interface is `rockpi-config`, not the helpers under `/usr/libexec`.

```sh
rockpi-config info
rockpi-config pinout
rockpi-config --json interfaces list
rockpi-config interfaces enable i2c7 --dry-run
rockpi-config persistence status
rockpi-config persistence verify  # same check as --check
rockpi-config audio status
rockpi-config audio test --silent
rockpi-config hostname set rockpi-01 --dry-run
rockpi-config lbu status
```

Use `--yes` instead of `--dry-run` only after reviewing the change. Changes to diskless settings require a separate `lbu commit`; overlays take effect on reboot. See [board operations](CLI-BOARD.md), [LBU and cache](CLI-ALPINE.md), [system settings](SYSTEM.md), [network setup](NETWORK.md) and [eMMC installation](INSTALL.md). Creation and adoption require the specific plan token. Detach only reports requirements. Installation requires a trusted raw image hash, exact eMMC CID and explicit backup acknowledgement; `--yes` never authorizes it.

Put `--json` first, before the command. It wraps command output in one object: `ok` (boolean), `exit_code` (integer), `output` (combined diagnostic text, not a stable field schema). Misplaced or duplicate `--json` is rejected before dispatch. Output bytes appear as Unicode code points 0–255. Treat identifiers, plans and logs as private. Zero means success for that request, not proof of persistence after a reboot. Usage errors normally return 2; any nonzero status is failure. Do not automatically retry a write after losing its result.

## Hardware and storage menus

- `rockpi-pinout` shows the [40-pin header reference](PINOUT.md), not live mux settings. Check the board revision and electrical limits before wiring.
- **Hardware → Configure interfaces** previews [I²C, PWM and SPI overlays](INTERFACES.md) against the installed DTB. These are opt-in boot settings, not runtime switches. The APK includes five compiled overlays from pinned, checksum-verified sources. Review the complete proposed list and conflicts before typing `OVERLAYS`.
- **Hardware → Audio devices** reports [playback endpoints](AUDIO.md). The separate `TEST` confirmation opens them for silent PCM only. This needs optional `alsa-utils`; it does not adjust the mixer.
- **Storage → Inspect existing ROCKDATA** is read-only. **Reattach** previews a [configuration-only adoption](ADOPTION.md) and requires `ADOPT`. [Removal review](DETACH.md) never detaches or deletes data. See [directory migration](MOUNTS.md) for adding directories to an active setup.
- **Storage → Install to eMMC** uses the [supervised installer](INSTALL.md). Use pristine SD media and an independently trusted raw image digest. Replacing a multi-partition factory GPT requires explicit layout approval and separate backup GPT authorization. Never delete partitions to bypass a refusal.
- **System and network settings** delegates to [stock Alpine setup commands](SYSTEM.md). Changes may disconnect a remote session.

A temporary Alpine 3.25.1 installation on eMMC verified all four existing mounts, the five-overlay plan and silent playback on analog and HDMI. The test did not apply overlays or verify header wiring.

## Physical menu test

On the Alpine 3.25.1 tools-enabled microSD image, `rockpi-config` set up LBU, selected `/home` and `/data`, and committed the configuration. After a cold boot, both directories were populated with test files. Adding `/srv` through the checklist left both existing mounts active and copied only `/srv`. After a second offline cold boot, `rockpi-config --check` verified all three ext4 binds. The existing files retained their inode numbers, permissions and contents, the migrated file matched, and the installed package inventory was unchanged. The root filesystem stayed in RAM. This did not test re-adoption or disabling a mapping.

## Check the active mounts

Run `rockpi-config --check` as root after reboot, before starting applications. Exit 0 means every configured directory currently resolves to its intended read-write ext4 bind on the verified ROCKDATA partition. A nonzero result means persistence was not verified, including when nothing is configured. See [recovery](RECOVERY.md) before restarting or changing mounts. This command does not write a probe file, repair storage, monitor future changes or block boot.

The checker passed on a ROCK Pi 4B+ running diskless Alpine 3.25.1 with all four directories active. In separate private mount namespaces on that board it rejected a missing `/srv` falling back to RAM, a second bind over `/srv` from the wrong directory, and a read-only `/srv` bind. The normal mounts remained active outside those namespaces.

## Offline package restoration

Keep the local boot repository in `/etc/apk/repositories`. For network packages, also save the exact repository URL used to populate the cache. `apk -X` alone applies to one invocation. On a 3.25.1 eMMC test the menu configured the cache, but a signed `tree` APK and its index were not enough: with only the boot repository saved, 28 of 29 packages returned. Adding the matching v3.25 main URL, running `apk --no-network add tree` and committing the configuration restored the exact 29-package inventory on the next offline cold boot. BusyBox also provides a `tree` command, so check `apk info -e tree`, not just whether the command exists.

## Storage & Persistence

1. Run `rockpi-info` and verify the boot medium. Keep a complete independent backup and a recovery card. Stop all writers and run `rockpi-config` as root in a trusted local maintenance environment.
2. Under Alpine setup, choose local backup and package cache on the boot partition. These call `setup-lbu` and `setup-apkcache`. The cache must be accessible while the initramfs reconstructs userspace; a later OpenRC mount is too late. Refresh the cache with Alpine's `apk cache download` and check its contents.
3. If no data partition exists, review [partition creation](PARTITION.md). Creating ROCKDATA formats the remaining space; it cannot recover an old partition. The operation is optional and never resizes the boot volume. Do not do this to an installer card that must retain its original image checksum.
4. Read [directory migration](MOUNTS.md) before selecting persistent directories. The mount configuration is best effort, not a boot interlock. A failed mount can leave a writable RAM directory. Do not start applications until you verify the mounted backing storage after reboot. Whole `/var` and service state migrations are intentionally unsupported.
5. Review changes, save explicitly with LBU, inspect the saved archive, then test an offline reboot with recovery access. Verify `mount`, `df`, the directory contents and the actual installed package list. An APK exit status alone does not establish that every package was restored.

On a 16 GB microSD booted on a ROCK Pi 4B+, the `0.3.0-r0` menu created a 13.56 GiB ext4 ROCKDATA partition. Read-only fsck passed, another plan reported no changes, and every byte after the MBR in the original 1 GiB boot image matched. The card no longer matches the raw installer digest; use a fresh image for provisioning. The `/home` and `/data` migration backend passed two cold boots on an existing eMMC data partition (see [test scope](MOUNTS.md)). Installing this package does not configure storage. A partition write or a copy to ext4 is persistent immediately; quitting the menu does not undo it.
