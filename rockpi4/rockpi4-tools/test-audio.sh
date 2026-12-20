#!/bin/sh
set -eu
cd "$(dirname "$0")"
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
sed 's|^root=$|root=$PWD|' audio >"$t/audio"
cd "$t"
mkdir bin
for cmd in awk tr readlink timeout; do ln -s "$(command -v "$cmd")" "bin/$cmd"; done
run() { PATH="$PWD/bin" /bin/sh audio "$@" >out 2>&1; }
check() { grep -Fxq "$1" out || { echo "Missing: $1"; cat out; exit 1; }; }
run status
check 'Board: unknown'
check 'Playback: no supported board PCM detected'
check 'aplay: unavailable (optional alsa-utils)'

dt=sys/firmware/devicetree/base
mkdir -p "$dt/sound" "$dt/hdmi-sound" "$dt/sound-dit" proc/asound
printf 'Radxa ROCK Pi 4B+\000' >"$dt/model"
printf 'radxa,rockpi4b-plus\000radxa,rockpi4\000rockchip,rk3399\000' >"$dt/compatible"
card() {
    mkdir -p "sys/class/sound/card$1/device"
    ln -s "$PWD/$dt/$2" "sys/class/sound/card$1/device/of_node"
}
card 2 sound; card 10 hdmi-sound; card 1 sound-dit; card 3 sound
cat >proc/asound/pcm <<'EOF'
00-00: PRIVATE USB : playback 1
01-00: dit : playback 1
02-00: es8316 : playback 1 : capture 1
03-00: capture : capture 1
10-00: hdmi : playback 1
EOF
cat >bin/aplay <<'EOF'
#!/bin/sh
echo "$*" >>calls
exit "${RESULT:-0}"
EOF
chmod +x bin/aplay
run status
check 'Board: Radxa ROCK Pi 4B+'
check 'aplay: available'
check 'Analog: hw:2,0'
check 'HDMI: hw:10,0'
check 'S/PDIF: hw:1,0'
[ ! -e calls ]
if grep -Eq 'PRIVATE|hw:(0|3),' out; then exit 1; fi
reject() { if run "$@"; then echo "Unexpected success: $*"; exit 1; fi; }
reject
reject status extra
reject silence hw:0,0
reject tone
[ ! -e calls ]
run silence || { cat out; exit 1; }
for n in 1 2 10; do
    echo "-q -D hw:$n,0 -t raw -f S16_LE -c 2 -r 48000 -d 1 /dev/zero"
done >expected
cmp expected calls
rm calls
RESULT=1 reject silence
check 'Analog: silent PCM failed'
rm calls
mv bin/aplay player
reject silence
mv player bin/aplay
mv proc/asound/pcm pcm
reject silence
mv pcm proc/asound/pcm
mv "$dt" proc/device-tree
dt=proc/device-tree
ln -snf "$PWD/$dt/sound" sys/class/sound/card2/device/of_node
run status
check 'Analog: hw:2,0'
# Intercept timeout for one run; previous tests exercised the real command.
rm bin/timeout
printf '%s\n' '#!/bin/sh' 'echo "$*" >limit' 'exit 137' >bin/timeout
chmod +x bin/timeout
reject silence
grep -q '^-s KILL 5 aplay ' limit
check 'Analog: silent PCM failed'
printf 'radxa,rockpi4b-plusX\000rockchip,rk3399\000' >"$dt/compatible"
reject silence
check 'Board: unknown'
[ ! -e calls ]
echo 'audio fixture checks passed'
