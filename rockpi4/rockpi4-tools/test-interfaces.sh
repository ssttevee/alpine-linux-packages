#!/bin/sh
set -eu
cd "$(dirname "$0")"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
root=$(cd "$root" && pwd)
# Run only a private copy, with fixed paths rooted at a disposable fixture.
cat > "$root/cli" <<'SH'
id() { echo "${UID_TEST:-0}"; }
media() {
    [ "$1" = boot ] && [ "$(cat mode)" = ro ] || return 1
    echo 'mmcblk1p1 /media/mmcblk1p1'
}
mount() {
    [ "$1 $3 $4" = '-o /dev/mmcblk1p1 /media/mmcblk1p1' ] || exit 90
    echo "$2" >> calls
    case $2 in
        remount,rw,nosuid,nodev,noexec,relatime)
            echo rw > mode
            if [ ! -e silent ]; then sed 's/ ro,/ rw,/g' original.mount > proc/self/mountinfo; fi
            [ ! -e rwfail ] ;;
        remount,ro,nosuid,nodev,noexec,relatime) [ ! -e rofail ] || return 1; echo ro > mode; cp original.mount proc/self/mountinfo ;;
        *) exit 91;;
    esac
}
mv() {
    command mv "$@" || return 1
    if [ -e corrupt ]; then echo broken > "$2"; fi
}
sync() { :; }
if [ -z "${REAL_DTC:-}" ]; then
    fdtoverlay() {
        [ "$1" = -i ] && [ "$2" = "./$dtb" ] && [ "$3" = -o ] || return 1
        cp "$2" "$4"
        shift 4
        echo "$*" > merged
        [ ! -e invalid ]
    }
fi
SH
sed -e 's|^cd /$|cd "$root"|' -e 's|/usr/libexec/rockpi4/media boot|media boot|g' interfaces >> "$root/cli"
export root
cd "$root"
b=media/mmcblk1p1/boot
cfg=$b/rockpi4.txt
mkdir -p "$b" run
echo ro > mode
echo '# overlays=first second' > "$cfg"
cli() { sh ./cli "$@"; }
reject() { if cli "$@" >out 2>err; then echo "unexpected success: $*" >&2; exit 1; fi; }
expect() { [ "$1" = "$2" ] || { echo "expected '$1', got '$2'" >&2; exit 1; }; }
expect 'Selected: none' "$(cli status)"
UID_TEST=1000 reject status
reject status extra
for bad in 'overlays=custom' 'overlays=pwm0 pwm0' 'foo=x' 'overlays=i2c2\noverlays=pwm1' '# note\000x' '# comment\\'; do
    printf '%b\n' "$bad" > "$cfg"
    reject status
done
echo '# preset' > "$cfg"
dtb=$b/dtbs-rockpi4/rockchip/rk3399-rock-pi-4b-plus.dtb
export dtb
pkg=usr/share/rockpi4/overlays
mkdir -p "${dtb%/*}" "$pkg" sys/block/mmcblk1/device proc/sys/kernel/random
echo 1234567890abcdef1234567890abcdef > sys/block/mmcblk1/device/cid
echo private > proc/sys/kernel/random/boot_id
mkdir -p proc/self
echo '22 1 179:1 / /media/mmcblk1p1 ro,nosuid,nodev,noexec,relatime - vfat /dev/mmcblk1p1 ro,relatime' > original.mount
cp original.mount proc/self/mountinfo
if [ -n "${REAL_DTC:-}" ]; then
    printf '/dts-v1/; / { test { status = "disabled"; }; };\n' | dtc -I dts -O dtb -o "$dtb"
    printf '/dts-v1/; /plugin/; &{/test} { status = "okay"; };\n' | dtc -I dts -O dtb -o "$pkg/i2c2.dtbo"
else
    printf '\320\015\376\355\000\000\000\050%032d' 0 > "$dtb"
    cp "$dtb" "$pkg/i2c2.dtbo"
fi
for n in i2c7 pwm0 pwm1 spi2; do cp "$pkg/i2c2.dtbo" "$pkg/$n.dtbo"; done
plan() {
    cli plan "$@" > preview || { echo 'missing valid plan' >&2; exit 1; }
    token=$(awk 'END {if ($1=="CONFIRM" && NF==2) print $2}' preview)
    expect 64 "${#token}"
}
plan spi2 i2c7
grep -q 'i2c7 spi2' preview
if [ -z "${REAL_DTC:-}" ]; then
    grep -q 'i2c7.dtbo .*spi2.dtbo$' merged
    touch invalid; reject plan i2c7; rm invalid
fi
reject plan pwm1 pwm1
reject plan 'pwm0 pwm1'
reject plan '../i2c2'
reject plan i2c6 spi2
mkdir "$b/overlays"
echo other > "$b/overlays/i2c7.dtbo"
reject plan i2c7
rm "$b/overlays/i2c7.dtbo"
printf junk >> "$pkg/pwm0.dtbo"
reject plan pwm0
cp "$pkg/pwm1.dtbo" "$pkg/pwm0.dtbo"
expect '# preset' "$(cat "$cfg")"
rmdir "$b/overlays"
plan spi2 i2c7
reject apply bad spi2 i2c7
reject apply "$token" spi2
echo '# changed' >> "$cfg"
reject apply "$token" spi2 i2c7
echo '# preset' > "$cfg"
echo other > proc/sys/kernel/random/boot_id
reject apply "$token" spi2 i2c7
[ ! -e calls ]
plan spi2 i2c7
touch rwfail
reject apply "$token" spi2 i2c7
expect ro "$(cat mode)"
rm rwfail
[ -s calls ]
touch silent
reject apply "$token" spi2 i2c7
expect '# preset' "$(cat "$cfg")"
rm silent
cli apply "$token" spi2 i2c7
expect ro "$(cat mode)"
expect 'Selected: i2c7 spi2' "$(cli status)"
expect '# preset' "$(cat "$cfg".bak.*)"
cmp "$pkg/i2c7.dtbo" "$b/overlays/i2c7.dtbo"
cmp "$pkg/spi2.dtbo" "$b/overlays/spi2.dtbo"
reject apply "$token" spi2 i2c7
plan i2c7 spi2
rm calls
cli apply "$token" i2c7 spi2 > out
[ ! -e calls ]
plan
cli apply "$token"
expect 'Selected: none' "$(cli status)"
expect '# preset' "$(cat "$cfg")"
[ -f "$b/overlays/spi2.dtbo" ]
plan i2c7
touch corrupt
reject apply "$token" i2c7
expect ro "$(cat mode)"
rm corrupt
echo '# preset' > "$cfg"
plan spi2
touch rofail
reject apply "$token" spi2
grep -q 'read-only' err
echo 'interfaces tests passed'
