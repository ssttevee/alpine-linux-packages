# Alpine system setup

`system-menu` takes no arguments. It opens a `dialog` submenu and returns on Back or Esc. Browsing does not change configuration. To start a utility, run `rockpi-config` as root, select a setting and type `RUN`. Cancel or any other answer leaves the utility unopened.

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

## Offline fixtures

Run from this directory with the Alpine images already present:

```sh
for version in 3.24 3.25; do
    tar cf - system-menu test-system.sh |
        docker run --rm -i --network none --read-only --cap-drop ALL \
            --tmpfs /tmp:exec --user 65534:65534 "alpine:$version" \
            sh -ec 'cd /tmp; tar xf -; sh -n system-menu; sh test-system.sh' || exit 1
done
```

The fixtures substitute `dialog`, the UID check and setup commands using an isolated search path. They exercise dispatch and cancellation, not live configuration or hardware.
