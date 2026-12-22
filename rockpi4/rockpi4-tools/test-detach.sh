#!/bin/sh
# Exercise real status parsing; relocate all lookups to a disposable directory.
set -eu
unset CDPATH
cd "$(dirname "$0")"
umask 077
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
sed 's|^base=$|base=..|' alpine-cli > "$t/alpine-cli"
for f in configure-mounts detach-plan; do
    sed -e "s|^cd /$|cd $t/fixture|" -e 's|^helper=.*|helper=../media|' \
        -e 's|^config=.*|config=../configure-mounts|' \
        -e "s/^owner=0$/owner=$(id -u)/" -e "s/^group=0$/group=$(id -g)/" "$f" > "$t/$f"
    grep -Fqx "cd $t/fixture" "$t/$f"
done
cd "$t"
grep -qx 'helper=../media' configure-mounts
grep -qx 'config=../configure-mounts' detach-plan
printf '%s\n' '#!/bin/sh' 'cat identity' > media
mkdir bin
cat > bin/blkid <<'EOF'
#!/bin/sh
case "$*" in
    '-p -o export /dev/mmcblk1p1') printf 'TYPE=vfat\nUUID=1C07-BC72\n';;
    '-c /dev/null -t UUID=1C07-BC72 -o device') cat matches;;
    *) exit 1;;
esac
EOF
chmod +x media configure-mounts alpine-cli bin/blkid
uuid=019b2cea-0000-4000-8000-123456789abc
reset() {
    rm -rf fixture
    mkdir -p fixture/etc fixture/run fixture/proc/self fixture/sys/class/block/mmcblk0p2 fixture/mnt/home fixture/mnt/root fixture/home fixture/root
    echo "mmcblk0p1 /media/mmcblk0p1 /dev/mmcblk0p2 $uuid" > fixture/identity
    echo 179:2 > fixture/sys/class/block/mmcblk0p2/dev
    printf '%s\n' '1 0 0:4 / / rw - tmpfs rootfs rw' \
        '2 1 179:2 / /mnt ro,nosuid,nodev,noexec - ext4 /dev/mmcblk0p2 ro,norecovery' > fixture/proc/self/mountinfo
    printf '%s\n' '# rockpi4 mounts home root' "# ROCKDATA $uuid" '/dev/mmcblk0p2 /mnt ext4 nodev,nosuid 0 0' \
        '/mnt/home /home none bind 0 0' '/mnt/root /root none bind 0 0' '# rockpi4 end' \
        '/dev/mmcblk0p1 /media/mmcblk0p1 vfat ro 0 0' > fixture/etc/fstab
    echo PRIVATE > fixture/mnt/home/.PRIVATE
}
reset
sh detach-plan > out
grep -Fx '/mnt/home: populated; /home: empty' out
grep -Fx '/mnt/root: empty; /root: empty' out
grep -F 'BLOCKED' out
grep -F 'backup' out
grep -F 'journal' out
grep -F 'volatile' out
grep -F 'Verify restore' out
if grep -E 'PRIVATE|CONFIRM' out; then exit 1; fi
reject() {
    if sh detach-plan "$@" > out 2> err || [ -s out ] || grep -Eq 'PRIVATE|CONFIRM' err || ! grep -q BLOCKED err; then
        echo 'expected a sanitized refusal' >&2; exit 1
    fi
}
reset
mv fixture/sys/class/block/mmcblk0p2 fixture/sys/class/block/mmcblk1p2
sed -i 's/mmcblk0/mmcblk1/g' fixture/identity fixture/proc/self/mountinfo fixture/etc/fstab
sed -i '$d' fixture/etc/fstab
stock='UUID=1C07-BC72 /media/mmcblk1p1 vfat noauto,ro 0 0'
echo "$stock" >> fixture/etc/fstab
echo /dev/mmcblk1p1 > fixture/matches
sh detach-plan > out
grep -Fx '/mnt/home: populated; /home: empty' out
echo /dev/mmcblk0p1 >> fixture/matches
reject
echo /dev/mmcblk1p1 > fixture/matches
echo '/dev/mmcblk1p1 /media/mmcblk1p1 vfat ro 0 0' >> fixture/etc/fstab
reject
sed -i '$d' fixture/etc/fstab
echo "$stock" >> fixture/etc/fstab
reject
sed -i '$d' fixture/etc/fstab
for entry in "UUID=ABCD-1234 ${stock#* }" "LABEL=BOOT ${stock#* }" \
    'UUID=1C07-BC72 /media/mmcblk1p1/ vfat noauto,ro 0 0' \
    'UUID=1C07-BC72 /media/mmcblk1p1 vfat bind 0 0'; do
    sed -i '$d' fixture/etc/fstab
    echo "$entry" >> fixture/etc/fstab
    reject
done
for record in '3 1 179:2 /home /home ro - ext4 /dev/mmcblk0p2 ro' \
    '3 1 179:2 / /else ro - ext4 alias ro' '3 1 0:5 / /mnt/home/PRIVATE rw - tmpfs tmpfs rw' \
    '3 1 0:5 / /root rw - tmpfs tmpfs rw' 'garbage'; do
    reset; echo "$record" >> fixture/proc/self/mountinfo; reject
done
for expr in '2d' 's/179:2/179:3/' 's/ro,/rw,/' 's/,nodev//' 's/,nosuid//' 's/,noexec//' \
    's/,norecovery//' 's/ro,norecovery/rw,norecovery/' 's/ext4/vfat/' 's/tmpfs/ext4/'; do
    reset; sed -i "$expr" fixture/proc/self/mountinfo; reject
done
reset; reject apply PRIVATE
reset; mkdir fixture/run/rockpi4-mounts; reject
reset; echo PRIVATE > fixture/identity; reject
reset; echo '# unmanaged' > fixture/etc/fstab; reject
reset; echo '/mnt/home /other none bind 0 0' >> fixture/etc/fstab; reject
reset; sed -i 's/bind/rbind/' fixture/etc/fstab; reject
for dir in mnt mnt/home root mnt/root run etc; do
    reset; chmod 777 "fixture/$dir"; reject
done
reset; chmod 755 fixture/mnt/root; reject
reset; chmod 666 fixture/etc/fstab; reject
reset; rmdir fixture/root; ln -s PRIVATE fixture/root; reject
reset; mv fixture/mnt/home fixture/PRIVATE; ln -s ../PRIVATE fixture/mnt/home; reject
reset; echo '/dev/alias /other ext4 rw 0 0' >> fixture/etc/fstab; reject
reset; echo 'tmpfs /other tmpfs bind 0 0' >> fixture/etc/fstab; reject
for dest in /alias /var/tmp /run; do
    reset; ln -s home fixture/alias; echo "tmpfs $dest tmpfs rw 0 0" >> fixture/etc/fstab; reject
done
reset; touch fixture/home/.PRIVATE; mkdir fixture/mnt/data fixture/mnt/srv fixture/srv
sed -i 's/mounts home root/mounts home root srv data/; /# rockpi4 end/i /mnt/srv /srv none bind 0 0\n/mnt/data /data none bind 0 0' fixture/etc/fstab
snapshot() { tar cf - fixture | sha256sum; }
before=$(snapshot)
sh detach-plan > out
grep -Fx '/mnt/home: populated; /home: populated' out
grep -Fx '/mnt/srv: empty; /srv: empty' out
grep -Fx '/mnt/data: empty; /data: absent' out
[ "$(snapshot)" = "$before" ]
reset
printf '%s\n' '#!/bin/sh' 'cat identity' 'if [ -e ../seen ]; then exit 1; fi' 'touch ../seen' > media
reject
echo 'detach plan fixtures passed'
