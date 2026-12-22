#!/bin/sh
set -eu
cd "$(dirname "$0")"
r=$(mktemp -d)
trap 'rm -rf "$r"' EXIT
export ROCKPI_INFO_ROOT=$r
check() {
    printf '%s\n' "$out" | grep -Fxq "$1" || { printf 'Missing: %s\n%s\n' "$1" "$out" >&2; exit 1; }
}
report() {
    out=$(sh ./rockpi-info 2>&1) || { printf '%s\n' "$out" >&2; exit 1; }
    case $out in *PRIVATE*|*PASS*) echo 'Sensitive data or qualification claim' >&2; exit 1;; esac
}
report
check 'Model: unknown'
check 'Kernel: unknown'
check 'Detected: unknown'
dt=$r/sys/firmware/devicetree/base
mkdir -p "$dt" "$r/etc" "$r/proc/sys/kernel" "$r/sys/class/thermal/thermal_zone2"
printf 'Radxa ROCK Pi 4B+\000' > "$dt/model"
printf 'radxa,rockpi4b-plus\000rockchip,rk3399\000' > "$dt/compatible"
echo 3.25.1 > "$r/etc/alpine-release"
echo 7.3.9-0-rockpi4 > "$r/proc/sys/kernel/osrelease"
printf 'processor : 0\nprocessor : 2\nSerial : PRIVATE\n' > "$r/proc/cpuinfo"
printf 'MemTotal: 1966080 kB\nMemAvailable: 524288 kB\n' > "$r/proc/meminfo"
echo cpu-thermal > "$r/sys/class/thermal/thermal_zone2/type"
echo 42500 > "$r/sys/class/thermal/thermal_zone2/temp"
report
check 'Model: Radxa ROCK Pi 4B+'
check 'Alpine: 3.25.1'
check 'Kernel: 7.3.9-0-rockpi4'
check 'CPU: Rockchip RK3399, 2 online'
check 'RAM: 1920 MiB total, 512 MiB available'
check 'CPU temperature: 42.5 C'

mkdir -p "$r/sys/block/mmcblk0/device" "$r/sys/block/mmcblk1/device" "$r/media/mmcblk1p1" "$r/etc/lbu"
echo MMC > "$r/sys/block/mmcblk0/device/type"
echo SD > "$r/sys/block/mmcblk1/device/type"
echo 33554432 > "$r/sys/block/mmcblk1/size"
printf '%s\n' 'tmpfs / tmpfs rw 0 0' '/dev/mmcblk1p1 /media/mmcblk1p1 vfat ro,PRIVATE 0 0' \
    '/dev/loop0 /.modloop squashfs ro 0 0' 'PRIVATE /media/PRIVATE nfs rw 0 0' > "$r/proc/mounts"
echo 'LBU_MEDIA="mmcblk1p1"' > "$r/etc/lbu/lbu.conf"
echo PRIVATE > "$r/media/mmcblk1p1/PRIVATE.apkovl.tar.gz"
mkdir -p "$r/sys/class/net/PRIVATE/wireless" "$r/sys/class/net/eth0/device" \
    "$r/sys/class/bluetooth/hci0" "$r/sys/class/sound/card1" "$r/sys/class/drm/renderD128"
report
check 'Detected: Ethernet Wi-Fi Bluetooth audio GPU'
check 'Media: mmcblk0 (eMMC, size unknown)'
check 'Media: mmcblk1 (SD, 16.0 GiB)'
check 'Mount: /media/mmcblk1p1 (read-only)'
check 'Modloop: mounted'
check 'Root: RAM (diskless)'
check 'LBU destination: mmcblk1p1'
check 'Saved overlay on mmcblk1p1: present'
check 'Detection only; hardware operation and boot source not verified.'

printf 'Radxa ROCK Pi 4B+ PRIVATE\033[31m' > "$dt/model"
echo 7.3.9-PRIVATE > "$r/proc/sys/kernel/osrelease"
echo 'LBU_MEDIA=$(echo PRIVATE >&2)' > "$r/etc/lbu/lbu.conf"
echo '/dev/PRIVATE / ext4 rw 0 0' > "$r/proc/mounts"
report
check 'Model: unknown'
check 'Kernel: unknown'
check 'Root: disk-backed'
check 'Modloop: not detected'
check 'LBU destination: unknown'
case $out in *'overlay on'*) exit 1;; esac
sh ./rockpi-info --help | grep -Fxq 'usage: rockpi-info'
if sh ./rockpi-info invalid 2>/dev/null; then exit 1; else [ "$?" = 2 ]; fi
echo 'rockpi-info fixture checks passed'
