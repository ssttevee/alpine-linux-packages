# Optional ROCK Pi 4B+ headphone profile

Run `./test.sh` with Docker and network access, or `./test.sh /path/to/new-directory` to also export the signed noarch APK under `aarch64/` and the disposable signer's public key under `keys/`. No host mounts, signing credentials, sound devices or ARM emulation are needed. The test installs into an aarch64 root and runs native Alpine 3.25 `alsaucm` (3.24 with `ALPINE_VERSION=3.24.4`) against it with simulated control ioctls. It checks discovery and mixer writes, not audio or physical jack sensing.

Alpine's `alsa-ucm-conf` 1.2.16.1-r0 supplies the lookup rules but neither exact Analog card alias. Its Rockchip ES8316 profiles configure capture and set DAC 192 and mixer 11 at boot. The shared codec headphone fragment expects a speaker, a different switch and `Headphone Jack` (singular).

This package only routes playback when a UCM client enables `Headphones` under `HiFi`. It sets DAC 108 on both channels before connecting the routes; disabling disconnects both. This is a starting level, not a volume limiter. No boot mixer changes, default PCM override, capture profile or automatic activation for non-UCM clients.
