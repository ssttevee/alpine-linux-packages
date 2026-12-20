# Optional 40-pin controllers on the ROCK Pi 4B+

Use as root on the running diskless board. Back up the boot medium first.
`status` reports the boot file's selection, not live drivers or pin ownership.
No interface changes until the next boot. The tool never reboots, commits an
apkovl, or installs a service.

```sh
interfaces=/usr/libexec/rockpi4/interfaces
"$interfaces" status
"$interfaces" plan i2c7 pwm0
# Review the target, pins and complete proposed selection. Substitute the
# last line's token (without the word CONFIRM):
"$interfaces" apply TOKEN i2c7 pwm0
```

Names **replace** the whole list, in table order. To turn everything off,
run `plan` with no names, then `apply TOKEN` with that plan's token. Unused
DTBO files remain on the medium. Identical configurations need no write.

| Name | Physical pins | Check before enabling |
| --- | --- | --- |
| i2c2 | 27 SDA, 28 SCL | Check add-on ID EEPROM wiring. |
| i2c7 | 3 SDA, 5 SCL | Identify the adapter by address `ff160000`, not bus number. |
| pwm0 | 11 | Do not share with VOP PWM. |
| pwm1 | 13 | Do not share with the UART HDCP group. |
| spi2 | 7 CLK, 29 MOSI, 31 MISO, 33 CS0 | Do not combine with camera wiring or I²C6. |

**Power off before wiring. Use 3.0 V logic.** Pins 3, 5, 27, 28, 29 and 31
have 4.7 kΩ pull-ups to 3.0 V; don't pull up to 3.3 or 5 V. Reserve the pins
exclusively, including against GPIO use. Leave UART2 (8/10) and SPI1 flash
pins (19/21/23/24) alone. PWM needs a consumer. SPI2 creates no slave or
`spidev` node. The tool cannot detect attached hardware or pin contention.

## Write and recovery rules

`media boot` must identify one supported read-only boot partition. The tool
requires its existing `boot/rockpi4.txt` (at most 4096 bytes): printable ASCII
without backslashes, blank lines, comments beginning with `#`, and at most
one `overlays=` line of unique listed names separated by single spaces.
Comments are retained; line endings become LF and the selection goes last.
Manage custom configurations separately. Active DTBOs must already match
`/usr/share/rockpi4/overlays/` byte for byte. A different file of the same
requested name blocks installation, even if currently inactive.

For nonempty selections, `fdtoverlay` tests the packaged files together on
`boot/dtbs-rockpi4/rockchip/rk3399-rock-pi-4b-plus.dtb`. This checks a merge,
not bootability, electrical safety or driver support. Recheck after updates.
The confirmation covers the boot session, medium, mount, original and proposed
configuration, base tree and relevant overlay state. Re-plan after changes.

Apply temporarily remounts the partition writable, copies and verifies a
unique `boot/rockpi4.txt.bak.*`, installs missing overlays and renames the
new configuration last. It attempts to restore and verify read-only mode even
on errors and checks file contents after remounting. Keep power stable and
exclude other writers. FAT updates are not power-loss atomic; file comparisons
are not independent raw reads. A change invalidates a pristine installer hash.

On failure, **do not reboot blindly**. Check mount state and inspect the medium
offline. Restore the verified backup or comment out the `overlays=` assignment
on the selected partition. Check leftover temporary files before deleting them.
Keep separate recovery media in case U-Boot stops on an overlay error.

## Fixture tests

Run `sh test-interfaces.sh` from the source directory. Root identity, boot
media, remounts and sync are simulated. `REAL_DTC=yes sh test-interfaces.sh`
uses Alpine's `dtc` and `fdtoverlay` with a generated test tree instead of
the merge stub. Neither mode exercises a physical device.
