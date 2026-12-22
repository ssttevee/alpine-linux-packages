#!/bin/sh
set -eu
cd "$(dirname "$0")"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export t
sed "s|^helpers=/usr/libexec/rockpi4$|helpers=$t|" board-cli > "$t/cli"
grep -Fxq "helpers=$t" "$t/cli"
cat > "$t/mock" <<'EOF'
#!/bin/sh
name=${0##*/}
echo "$name${*:+ $*}" >> "$t/log"
case "$name $*" in
    'media ') echo 'Verified media';;
    'adopt-plan ') echo 'Candidates';;
    'detach-plan ') echo 'Read-only review';;
    'check-mounts ') echo 'Mount check'; exit "${check_rc:-0}";;
    'configure-mounts status') echo 'Media'; echo "Selected: ${mounts-none}";;
    'interfaces status') echo "Selected: ${pins-none}";;
    'interfaces plan'|'interfaces plan '*)
        echo "Selected: ${now-${pins-none}}"
        echo "${last-CONFIRM abc}";;
    'configure-mounts plan '*)
        echo "Selected: ${now-${mounts-none}}"
        echo "${last-CONFIRM abc}";;
    'create-partition plan'|'adopt-plan plan')
        echo 'Review target'
        echo "${last-CONFIRM abc}"
        exit "${plan_rc:-0}";;
    'alpine-cli policy '*) exit "${policy_rc:-0}";;
    *' apply '*) exit "${apply_rc:-0}";;
    *) exit 99;;
esac
EOF
chmod +x "$t/mock"
for name in media create-partition adopt-plan detach-plan configure-mounts check-mounts interfaces alpine-cli; do
    ln -s mock "$t/$name"
done
fail() { echo "FAIL: $*" >&2; cat "$t/out" "$t/log" >&2; exit 1; }
run() {
    result=$1; shift
    : > "$t/log"
    rc=0
    sh "$t/cli" "$@" </dev/null > "$t/out" 2>&1 || rc=$?
    [ "$rc" = "$result" ] || fail "$* returned $rc, expected $result"
}
log() { [ "$(cat "$t/log")" = "$1" ] || fail "expected log: $1"; }
output() { grep -Fxq "$1" "$t/out" || fail "missing: $1"; }
run 0 storage status; output 'Verified media'
run 0 storage inspect; log adopt-plan
run 0 storage detach; log detach-plan
run 2 storage detach --yes; log ''
run 0 persistence status; output 'Selected: none'
check_rc=1 run 1 persistence verify; output 'Mount check'
run 0 interfaces list; output 'Selected: none'
for op in create adopt; do
    run 2 storage "$op" --yes; log ''
    run 2 storage "$op" --confirm ''; log ''
    run 0 storage "$op" --dry-run; output 'CONFIRM abc'
    run 1 storage "$op" --confirm stale
    if grep -q ' apply ' "$t/log"; then fail 'stale confirmation'; fi
done
run 0 storage create --confirm abc
log 'create-partition plan
create-partition apply abc'
last='/dev/mmcblk0p2 already provisioned (ext4 ROCKDATA); no changes.' run 0 storage create --confirm abc
log 'create-partition plan'
plan_rc=1 run 1 storage create --confirm abc; log 'create-partition plan'
last='CONFIRM abc extra' run 1 storage create --confirm abc; log 'create-partition plan'
mounts='home data' run 0 storage adopt --confirm abc
log 'configure-mounts status'; output 'No changes.'
policy_rc=1 run 1 storage adopt --confirm abc
log 'configure-mounts status
adopt-plan plan
alpine-cli policy home data root srv'
run 0 storage adopt --confirm abc
log 'configure-mounts status
adopt-plan plan
alpine-cli policy home data root srv
adopt-plan apply abc'
run 2 persistence enable --yes; log ''
run 2 persistence enable home; log ''
run 2 persistence enable --yes home; log ''
run 2 persistence enable home home --yes; log ''
run 2 persistence enable 'root srv' --yes; log ''
run 2 persistence enable var --yes; log ''
mounts='srv home' run 0 persistence enable home data --dry-run
log 'configure-mounts status
configure-mounts plan srv home data
alpine-cli policy srv home data'
mounts='srv home' run 0 persistence enable home --yes
log 'configure-mounts status'; output 'No changes.'
mounts='home home' run 1 persistence enable data --yes; log 'configure-mounts status'
policy_rc=1 run 1 persistence enable root --yes
log 'configure-mounts status
configure-mounts plan root
alpine-cli policy root'
run 0 persistence enable data root --yes
log 'configure-mounts status
configure-mounts plan data root
alpine-cli policy data root
configure-mounts apply abc data root'
now=home run 1 persistence enable data --yes
log 'configure-mounts status
configure-mounts plan data'
run 2 interfaces enable --yes; log ''
run 2 interfaces disable bogus --yes; log ''
run 2 interfaces set spi2 spi2 --yes; log ''
run 2 interfaces set --dry-run --yes; log ''
pins=spi2 run 0 interfaces enable pwm0 --dry-run
log 'interfaces status
interfaces plan spi2 pwm0'
pins='spi2 pwm1' run 0 interfaces disable spi2 --yes
log 'interfaces status
interfaces plan pwm1
interfaces apply abc pwm1'
pins='spi2 pwm1' run 0 interfaces set pwm1 spi2 --yes; log 'interfaces status'
pins=spi2 run 0 interfaces set --yes
log 'interfaces status
interfaces plan
interfaces apply abc'
pins=i2c2 run 0 interfaces disable i2c7 --yes; log 'interfaces status'
pins=bad run 1 interfaces set --yes; log 'interfaces status'
now=i2c2 run 1 interfaces enable i2c7 --yes
log 'interfaces status
interfaces plan i2c7'
last='no token' run 1 interfaces enable i2c7 --yes
log 'interfaces status
interfaces plan i2c7'
apply_rc=1 run 1 interfaces set spi2 --yes
log 'interfaces status
interfaces plan spi2
interfaces apply abc spi2'
echo 'board-cli mock tests passed'
