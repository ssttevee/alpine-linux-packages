# ROCK Pi 4B+ audio checks

Run `/usr/libexec/rockpi4/audio status` for a read-only inventory. It checks
for `aplay` without running it. No packages are installed. An unknown board or
missing PCM is a valid inventory result, not evidence that audio is broken.

The helper checks the running device tree for the Radxa ROCK Pi 4B+ model,
board compatible and RK3399 SoC. It matches playback device 0 in
`/proc/asound/pcm` to each card's `device/of_node` under `/sys/class/sound`.
Only `sound` (Analog), `hdmi-sound` (HDMI) and `sound-dit` (S/PDIF) qualify.
Card numbers can change. USB devices, capture-only PCMs and cards without a
matching node are skipped. Enumeration does not prove a sink is connected.

## Optional silent test

With `aplay` from Alpine's `alsa-utils` available and the outputs idle, run
`/usr/libexec/rockpi4/audio silence` explicitly. Opening hardware can cause a
click even with zero samples. Keep headphones off during the test.

The helper sends one second of raw signed 16-bit little-endian stereo zeros
from `/dev/zero` at 48 kHz to each detected `hw:N,0`, once per output, with a
five-second timeout per attempt. It never selects the default PCM, changes
mixer controls, records, or generates tones. A busy device, disconnected
sink or unsupported format can cause failure. Success only means `aplay`
accepted the silent stream; it does not verify routing or audible output.

Exit status: 0 for inventory or successful tests of all detected outputs,
1 for missing test prerequisites, no eligible outputs or any failed test,
2 for invalid arguments. No device or playback options are accepted.

Run `sh test-audio.sh` in the source directory for offline fixture tests.
They substitute device-tree, sysfs and procfs data and a recording stub for
`aplay`; no sound device is needed or opened.
