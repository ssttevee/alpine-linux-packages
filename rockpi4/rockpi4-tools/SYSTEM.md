# Alpine system setup

With no arguments, `system-menu` opens a `dialog` submenu and returns on Back or Esc. Browsing does not change configuration. To start a utility, run `rockpi-config` as root, select a setting and type `RUN`. Cancel or any other answer leaves the utility unopened.

| Setting | Interactive command from `alpine-conf` |
| --- | --- |
| Hostname | `setup-hostname` |
| Network interfaces | `setup-interfaces` |
| Time zone | `setup-timezone` |
| Time synchronization | `setup-ntp` |
| SSH server | `setup-sshd` |
| APK repositories | `setup-apkrepos` |

Keep a local console available before changing networking or SSH: you can lose remote access. Check that repository choices retain the boot medium and any package sources needed for offline boots.

`RUN` hands the terminal directly to the named command, without arguments or scripted answers. If it's missing, the menu reports that instead of installing anything. Alpine's own prompts may display local settings; use a private terminal. The menu does not collect configuration values or log the session. Alpine may write files, install packages or change services immediately. An error or interruption does not undo earlier changes.

On diskless systems, inspect `lbu status` and verify the intended backup medium before manually running `lbu commit` if you want to save changes. The menu never runs `lbu`. A configuration backup is not a package cache; ensure required packages will be available at boot.

## Noninteractive commands

`rockpi-config` accepts these arguments directly. The installed helpers
`/usr/libexec/rockpi4/system-cli` and `system-menu` accept the same forms.

```text
hostname set NAME                    (--dry-run|--yes)
timezone set AREA                    (--dry-run|--yes)
ssh setup (openssh|dropbear)         (--dry-run|--yes)
ssh (enable|disable)                 (--dry-run|--yes)
network (enable|disable)             (--dry-run|--yes)
ntp setup (busybox|chrony|openntpd)  (--dry-run|--yes)
ntp (enable|disable)                 (--dry-run|--yes)
repositories (add|remove) (main|community) (--dry-run|--yes)
```

Choose exactly one trailing flag. `--dry-run` prints the requested change
without installing packages or changing services. Provider setup previews
do not check availability; SSH/NTP enable and disable inspect installed state
to identify the service, even in a preview. `--yes`
requires root, skips already configured state and verifies the result. For
example, preview `rockpi-config timezone set Europe/Paris --dry-run`, then
replace `--dry-run` with `--yes` to apply. Missing flags and malformed commands
fail instead of prompting. No credentials, arbitrary URLs or scripted answers
are accepted. The helper closes input and suppresses setup and service output.
Failures can leave partial changes; check local state before retrying.

* `hostname` uses `setup-hostname` for `/etc/hostname` (not a live rename).
  Use at most 63 ASCII letters, digits, dots and hyphens; each dot-separated
  label must begin and end with a letter or digit.
* `timezone` uses `setup-timezone -i AREA`. Alpine installs or retains `tzdata`
  and validates the zone against it; even an unknown zone may install `tzdata`.
* `network` controls the existing OpenRC `networking` service and its `boot`
  runlevel. Apply rejects entries outside `boot` and entries that are not
  symlinks resolving to `/etc/init.d/networking`. As with SSH and NTP, it
  verifies live status after start or stop before running `rc-update`, then
  rechecks both states. **Network and SSH changes can disconnect you.**
* `repositories` manages one apk-tools 3 drop-in per component at
  `/etc/apk/repositories.d/rockpi4-COMPONENT.list`, using the official HTTPS
  Alpine CDN and the stable branch from `/etc/alpine-release`. Removal only
  accepts the exact expected file; review branch changes manually. Existing
  boot media and other repository lists are not edited or deduplicated.
  Index refresh is separate. No CLI command runs `lbu`.

## SSH and NTP providers

Preview with `rockpi-config ssh setup dropbear --dry-run` or
`rockpi-config ntp setup chrony --dry-run`. Applying with `--yes` installs
only missing packages via noninteractive `apk add`, starts the service with
`rc-service`, then adds it to `default` with `rc-update` as needed. It checks
installed packages, executables, OpenRC status and the runlevel link. Repeating
the command does not reinstall or restart a configured provider.

| Choice | Daemon package | OpenRC package | Service |
| --- | --- | --- | --- |
| openssh | openssh-server | openssh-server-common-openrc | sshd |
| dropbear | dropbear | dropbear-openrc | dropbear |
| busybox | busybox | busybox-openrc | ntpd |
| chrony | chrony | chrony-openrc | chronyd |
| openntpd | openntpd | openntpd-openrc | openntpd |

`enable` and `disable` never install packages. They use the single running
or default-enabled provider, otherwise the sole available service. If several
are idle, `disable` succeeds without changes, including on repeat runs;
use explicit `setup` to enable one. Conflicting active providers,
unexpected runlevels or invalid links require manual resolution. Setup never
stops or removes a competitor: disable it first from a local console.
OpenNTPD replaces `/usr/sbin/ntpd`; BusyBox cannot be selected while it is
installed, even if stopped.

Starting SSH can expose a listener immediately. Review authentication and
network access first; the CLI does not provision accounts or keys. NTP uses
the daemon's configuration without running `setup-ntp` or forcing a one-shot
sync. Running status does not prove reachability or clock synchronization.

## Offline fixtures

Run from this directory with the Alpine images already present:

```sh
for version in 3.24 3.25; do
    tar cf - system-menu system-cli test-system.sh |
        docker run --rm -i --network none --read-only --cap-drop ALL \
            --tmpfs /tmp:exec --user 65534:65534 "alpine:$version" \
            sh -ec 'cd /tmp; tar xf -; sh -n system-menu; sh -n system-cli; sh test-system.sh' || exit 1
done
```

The fixtures substitute `dialog`, UID checks, setup commands, APK and OpenRC using an isolated search path. A disposable copy redirects configuration and daemon paths to a temporary tree. Tests cover menu confirmation and cancellation, CLI previews, validation, apply, repeat runs, provider conflicts and failures, not live services or hardware.
