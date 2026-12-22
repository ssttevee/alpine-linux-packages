#!/bin/sh
# Relocate into a regular-file fixture. Never run mount or media on the host.
set -eu
unset CDPATH
cd "$(dirname "$0")"
umask 077
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
sed 's|^base=$|base=..|' alpine-cli > "$t/alpine-cli"
sed -e 's|^cd /$|cd fixture|' -e 's|^helper=.*|helper=../media|' \
    -e 's|^export PATH=.*|export PATH="../bin:$PATH"|' -e "s/^owner=0$/owner=$(id -u)/" \
    -e "s/^group=0$/group=$(id -g)/" adopt-plan > "$t/check"
sed -e 's|^cd /$|cd fixture|' -e 's|^helper=.*|helper=../media|' \
    -e "s/^owner=0$/owner=$(id -u)/" configure-mounts > "$t/reader"
cd "$t"
grep -qx 'cd fixture' reader
grep -qx 'helper=../media' reader
grep -qx 'cd fixture' check
grep -qx 'helper=../media' check
grep -qx 'export PATH="../bin:$PATH"' check
mkdir bin
cat > media <<'EOF'
#!/bin/sh
[ "$#" = 0 ] && [ ! -e bad ] || exit 1
if [ -e late ] && [ -n "$(find etc -name '.fstab.*')" ]; then touch home/.PRIVATE; fi
cat identity
EOF
cat > bin/mount <<'EOF'
#!/bin/sh
set -eu
echo mount >> ../log
[ "$*" = '-t ext4 -o ro,noload,nodev,nosuid,noexec /dev/mmcblk0p2 run/rockpi4-mounts/probe' ]
mv "$6" empty; mv disk "$6"
cat record >> proc/self/mountinfo
if [ -e change ]; then echo PRIVATE > identity; fi
if [ -e interrupt ]; then kill -TERM "$PPID"; fi
EOF
cat > bin/umount <<'EOF'
#!/bin/sh
set -eu
[ "$*" = run/rockpi4-mounts/probe ]
echo umount >> ../log
[ ! -e busy ]
mv "$1" disk; mv empty "$1"
sed -i '$d' proc/self/mountinfo
EOF
cat > bin/blkid <<'EOF'
#!/bin/sh
case "$*" in
    '-p -o export /dev/mmcblk0p1') printf 'TYPE=vfat\nUUID=1C07-BC72\n';;
    '-c /dev/null -t UUID=1C07-BC72 -o device') cat matches;;
    *) exit 1;;
esac
EOF
chmod +x bin/* media alpine-cli
uuid=019b2cea-0000-4000-8000-123456789abc
reset() {
    rm -rf fixture
    : > log
    mkdir -p fixture/etc fixture/run fixture/mnt fixture/home fixture/root fixture/srv fixture/proc/self fixture/sys/class/block/mmcblk0p2 fixture/disk/home fixture/disk/data fixture/sbin
    touch fixture/sbin/mkmntdirs fixture/disk/home/.PRIVATE
    chmod +x fixture/sbin/mkmntdirs
    echo "mmcblk0p1 /media/mmcblk0p1 /dev/mmcblk0p2 $uuid" > fixture/identity
    echo '179:2' > fixture/sys/class/block/mmcblk0p2/dev
    echo '1 0 0:4 / / rw - tmpfs rootfs rw' > fixture/proc/self/mountinfo
    echo '2 1 179:2 / /run/rockpi4-mounts/probe ro,nosuid,nodev,noexec - ext4 /dev/mmcblk0p2 ro,norecovery' > fixture/record
    echo '# unrelated' > fixture/etc/fstab
}
reset
sh check > out 2> err
grep -Fx 'Candidates: home data' out
[ "$(cat log)" = "$(printf 'mount\numount')" ]
[ ! -e fixture/run/rockpi4-mounts ] && [ -f fixture/disk/home/.PRIVATE ] || exit 1
[ ! -e fixture/data ] && [ "$(cat fixture/etc/fstab)" = '# unrelated' ] || exit 1
if grep -E 'PRIVATE|CONFIRM' out err; then exit 1; fi
reject() {
    if sh check "$@" > out 2> err || [ -s out ] || grep -q PRIVATE err; then
        echo 'Unexpected acceptance or disclosure' >&2; exit 1
    fi
    [ ! -e fixture/run/rockpi4-mounts ] || [ -e fixture/busy ] || exit 1
}
pre() { reject "$@"; [ ! -s log ]; }
reset
stock='UUID=1C07-BC72 /media/mmcblk0p1 vfat noauto,ro 0 0'
echo "$stock" > fixture/etc/fstab
echo /dev/mmcblk0p1 > fixture/matches
sh check plan > out
token=$(awk '/^CONFIRM / {print $2}' out)
echo /dev/mmcblk1p1 >> fixture/matches
: > log
pre apply "$token"
echo /dev/mmcblk0p1 > fixture/matches
sh check apply "$token" > out
grep -Fx "$stock" fixture/etc/fstab
reset; echo /dev/mmcblk0p1 > fixture/matches
printf '%s\n' "$stock" "/dev/mmcblk0p1 ${stock#* }" >> fixture/etc/fstab
pre plan
for entry in "UUID=ABCD-1234 ${stock#* }" "LABEL=BOOT ${stock#* }" \
    'UUID=1C07-BC72 /media/mmcblk0p1/ vfat noauto,ro 0 0' \
    'UUID=1C07-BC72 /media/mmcblk0p1 vfat bind 0 0' "$stock"; do
    reset; echo /dev/mmcblk0p1 > fixture/matches
    echo "$entry" > fixture/etc/fstab
    if [ "$entry" = "$stock" ]; then echo "$stock" >> fixture/etc/fstab; fi
    pre plan
done
reset; pre apply PRIVATE
reset; touch fixture/bad; pre
reset; : > fixture/identity; pre
reset; echo PRIVATE >> fixture/identity; pre
reset; sed -i 's|/dev/mmcblk0|/dev/mmcblk1|' fixture/identity; pre
reset; chmod 777 fixture/run; pre
reset; touch fixture/mnt/.PRIVATE; pre
reset; chmod 666 fixture/etc/fstab; pre
for dest in /alias /var/tmp /run; do
    reset; ln -s home fixture/alias; echo "tmpfs $dest tmpfs rw 0 0" >> fixture/etc/fstab; pre
done
for entry in '# rockpi4 mounts home' 'foo /home/PRIVATE tmpfs rw 0 0' \
    '/mnt/root /else none bind 0 0' "UUID=$uuid /else ext4 rw 0 0" \
    'LABEL=ROCKDATA /else ext4 rw 0 0' '/dev/mmcblk0p2 /else ext4 rw 0 0' \
    'tmpfs /./srv tmpfs rw 0 0' 'tmpfs /da\\164a tmpfs rw 0 0'; do
    reset; echo "$entry" >> fixture/etc/fstab; pre
done
for record in '2 1 179:2 / /else ro - ext4 alias ro' '2 1 0:5 / /data/PRIVATE rw - tmpfs tmpfs rw' 'garbage'; do
    reset; echo "$record" >> fixture/proc/self/mountinfo; pre
done
for expr in 's/179:2/179:3/' 's/ro,/rw,/' 's/,nodev//' 's/ro,norecovery/rw/' 's/ext4/vfat/'; do
    reset; sed -i "$expr" fixture/record; reject; grep -qx umount log
done
reset; touch fixture/busy; reject
reset; touch fixture/change; reject; grep -qx umount log
reset; touch fixture/interrupt; reject; grep -qx umount log
reset; ln -s PRIVATE fixture/disk/lost+found; reject
reset; chmod 777 fixture/disk; reject
reset; chmod 775 fixture/disk/home; reject
reset; mkdir fixture/disk/root; chmod 755 fixture/disk/root; reject
reset; mkdir fixture/disk/root; chmod 755 fixture/root; reject
reset; touch fixture/home/.PRIVATE; reject
reset; rm fixture/sbin/mkmntdirs; reject
reset; ln -s PRIVATE fixture/disk/root; reject
reset; touch fixture/disk/srv; reject
reset; ln -s PRIVATE fixture/data; reject
reset; mkdir fixture/disk/.rockpi4.PRIVATE; reject
reset; rm -rf fixture/disk/home fixture/disk/data; reject
reset; mkdir fixture/disk/root fixture/disk/srv fixture/disk/lost+found
printf '%s\n' '/dev/cdrom /media/cdrom iso9660 noauto,ro 0 0' '/dev/usbdisk /media/usb vfat noauto,ro 0 0' '/dev/mmcblk0p1 /media/mmcblk0p1 vfat ro 0 0' >> fixture/etc/fstab
sh check > out
grep -Fx 'Candidates: home root srv data' out
reset
cat > block <<EOF
# rockpi4 mounts home data
# ROCKDATA $uuid
/dev/mmcblk0p2 /mnt ext4 nodev,nosuid 0 0
/mnt/home /home none bind 0 0
/mnt/data /data none bind 0 0
# rockpi4 end
EOF
sh check plan > out || { echo 'Eligible plan refused' >&2; exit 1; }
sed -n '/^# rockpi4 mounts /,/^# rockpi4 end$/p' out | cmp - block
token=$(awk '/^CONFIRM / {print $2}' out)
printf '%s\n' "$token" | grep -Eq '^ADOPT-[0-9a-f]{16}$'
[ "$(cat fixture/etc/fstab)" = '# unrelated' ]
[ ! -e fixture/run/rockpi4-mounts ]
cat fixture/etc/fstab block > expected
sh check apply "$token" > out || { echo 'Eligible apply refused' >&2; exit 1; }
cmp expected fixture/etc/fstab
[ "$(stat -c %a fixture/etc/fstab)" = 600 ]
[ "$(cat log)" = "$(printf 'mount\numount\nmount\numount')" ]
[ ! -e fixture/run/rockpi4-mounts ]
[ ! -e fixture/data ]
[ -f fixture/disk/home/.PRIVATE ]
sh reader status > out
grep -Fx 'Selected: home data' out
reject apply "$token"
cmp expected fixture/etc/fstab
reset; printf '# truncated' > fixture/etc/fstab; pre plan
reset; ln fixture/etc/fstab fixture/copy; pre plan
reset; echo '3 1 0:6 / /etc rw - ext4 /dev/other rw' >> fixture/proc/self/mountinfo; pre plan
reset; echo '3 1 0:6 / /etc/fstab rw - tmpfs tmpfs rw' >> fixture/proc/self/mountinfo; pre plan
reset; pre apply; pre plan home; pre apply "$token" data
for fault in stale uuid duplicate layout mode ram hidden late busy; do
    reset
    sh check plan > out
    token=$(awk '/^CONFIRM / {print $2}' out)
    case $fault in
        stale) echo '# changed' >> fixture/etc/fstab;;
        uuid) sed -i 's/abc$/def/' fixture/identity;;
        duplicate) cp fixture/identity id; cat id >> fixture/identity;;
        layout) mkdir fixture/disk/srv;;
        mode) chmod 755 fixture/disk/home;;
        ram) chmod 755 fixture/home;;
        hidden) touch fixture/home/.PRIVATE;;
        late|busy) touch "fixture/$fault";;
    esac
    cp fixture/etc/fstab before
    reject apply "$token"
    cmp before fixture/etc/fstab
    [ -z "$(find fixture/etc -name '.fstab.*')" ]
done
echo 'adoption plan fixtures passed'
