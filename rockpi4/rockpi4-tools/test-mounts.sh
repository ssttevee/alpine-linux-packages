#!/bin/sh
# Exercise a relocated copy; no real media probes, mounts or host paths.
set -eu
cd "$(dirname "$0")"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
sed -e "s|^cd /$|cd '$t/fixture'|" -e 's|^helper=.*|helper=../media|' \
    -e 's|^checker=.*|checker=../check-mounts|' \
    -e 's|^export PATH=.*|export PATH="../bin:$PATH"|' -e "s/^owner=0$/owner=$(id -u)/" \
    -e "s/^group=0$/group=$(id -g)/" configure-mounts > "$t/check"
sed -e "s|^cd /$|cd '$t/fixture'|" -e 's|^config=.*|config=../check|' \
    -e "s/^owner=.*/owner=$(id -u):$(id -g)/" -e 's|stat -c|../fake-stat -c|g' check-mounts > "$t/check-mounts"
cd "$t"
cat > fake-stat <<'EOF'
#!/bin/sh
if [ "$2" = '%d:%i' ] && [ ! -e mismatch ]; then set -- "$1" "$2" "${3#mnt/}"; fi
exec stat "$@"
EOF
chmod +x check check-mounts fake-stat
mkdir bin fixture
printf '#!/bin/sh\ncat identity\n' > media
chmod +x media
uuid=019b2cea-0000-4000-8000-123456789abc
reset() {
    rm -rf fixture
    mkdir -p fixture/etc fixture/run fixture/mnt fixture/home fixture/root fixture/srv fixture/proc/self fixture/sys/class/block/mmcblk0p2
    chmod 700 fixture/root
    mkdir fixture/sbin
    touch fixture/sbin/mkmntdirs
    chmod +x fixture/sbin/mkmntdirs
    echo "mmcblk0p1 /media/mmcblk0p1 /dev/mmcblk0p2 $uuid" > fixture/identity
    echo '179:2' > fixture/sys/class/block/mmcblk0p2/dev
    echo '1 0 0:4 / / rw - tmpfs rootfs rw' > fixture/proc/self/mountinfo
    echo '# unrelated' > fixture/etc/fstab
}
reject() {
    if sh check "$@" > out 2> err || grep -q '^CONFIRM ' out; then
        echo "Unexpected acceptance: $*" >&2; cat out err >&2; exit 1
    fi
}
cat > bin/mount <<'EOF'
#!/bin/sh
set -eu
[ "$5" = /dev/mmcblk0p2 ] && [ "$6" = mnt ] || exit 1
case $4 in ro,noload,*) mode=ro;; rw,*) mode=rw;; *) exit 1;; esac
mv mnt empty; mv disk mnt
echo "2 1 179:2 / /mnt $mode - ext4 /dev/mmcblk0p2 $mode" >> proc/self/mountinfo
echo "$mode" >> ../log
EOF
cat > bin/umount <<'EOF'
#!/bin/sh
set -eu
[ "$1" = mnt ]; mv mnt disk; mv empty mnt
if [ -e late ] && [ "$(tail -1 ../log)" = rw ]; then mkdir mnt/data; fi
sed -i '$d' proc/self/mountinfo
EOF
chmod +x bin/*
reset
mkdir fixture/disk
sh check status > out
grep -Fx 'Selected: none' out || { echo 'No selection status' >&2; exit 1; }
plan() {
    sh check plan "$@" > out
    token=$(awk 'END {if ($1=="CONFIRM") print $2}' out)
    [ -n "$token" ] || { echo 'No plan token' >&2; exit 1; }
}
echo secret > fixture/home/.profile
chmod 640 fixture/home/.profile
ln -s .profile fixture/home/link
echo old > fixture/disk/other
rm fixture/sbin/mkmntdirs
reject plan data
touch fixture/sbin/mkmntdirs; chmod +x fixture/sbin/mkmntdirs
plan home data
grep -Fxq '/dev/mmcblk0p2 /mnt ext4 nodev,nosuid 0 0' out
grep -Fq '/mnt/home /home none bind' out
grep -Fq 'empty /data mountpoint' out
grep -Fxq '/mnt/data /data none bind 0 0' out
[ ! -e fixture/data ]
[ "$(cat log)" = ro ] && [ ! -e fixture/disk/home ] || exit 1
reject apply wrong home data
reject apply "$token" home
echo different > fixture/home/.profile
reject apply "$token" home data
! grep -q rw log || exit 1
plan home data
sh check apply "$token" home data > out
grep -q 'lbu commit' out
cmp fixture/home/.profile fixture/disk/home/.profile
[ "$(stat -c '%u:%g:%a' fixture/disk/home/.profile)" = "$(stat -c '%u:%g:%a' fixture/home/.profile)" ]
[ "$(readlink fixture/disk/home/link)" = .profile ]
[ "$(cat fixture/disk/other)" = old ]
[ -d fixture/disk/data ] && [ -d fixture/data ] || exit 1
grep -Fxq '# unrelated' fixture/etc/fstab
printf '\n# LBU\n/dev/mmcblk0p1\t/media/mmcblk0p1\tvfat\tro,noauto 0 0\n' > trailing
cat trailing >> fixture/etc/fstab
sh check status | grep -Fx 'Selected: home data'
cp fixture/etc/fstab before
for line in '/dev/mmcblk0p1 /media/mmcblk0p1 vfat ro,noauto 0 0' \
    '# rockpi4 end' '# rockpi4 mounts home' 'tmpfs /home tmpfs defaults 0 0' \
    '/dev/mmcblk0p2 /other ext4 defaults 0 0' 'tmpfs /mnt/home tmpfs defaults 0 0'; do
    echo "$line" >> fixture/etc/fstab
    reject status
    reject plan home data srv
    cp before fixture/etc/fstab
done
echo 'tmpfs /srv tmpfs defaults 0 0' >> fixture/etc/fstab
reject plan home data srv
cp before fixture/etc/fstab
sh check plan home data > out
if grep -q '^CONFIRM' out; then exit 1; fi
reject plan home
cmp fixture/etc/fstab before
echo new > fixture/home/later
reject plan home data srv
rm fixture/home/later
reject plan home data srv
mv fixture/mnt fixture/empty; mv fixture/disk fixture/mnt
mi=fixture/proc/self/mountinfo
cat >> "$mi" <<'EOF'
2 1 179:2 / /mnt rw,nodev,nosuid - ext4 /dev/mmcblk0p2 rw
3 1 179:2 /home /home rw,nodev,nosuid - ext4 /dev/mmcblk0p2 rw
4 1 179:2 /data /data rw,nodev,nosuid - ext4 /dev/mmcblk0p2 rw
EOF
echo persistent > fixture/mnt/home/later
echo untouched > fixture/mnt/data/old
echo new > fixture/srv/file
: > log
sh check-mounts > out
plan srv data home
grep -Fx '# rockpi4 mounts home data srv' out
grep -Fx 'Keep verified mounts active: home data' out
cp "$mi" live
for change in '2d' '3d' '4s|/data /data|/home /data|' '3s|nodev,||' '4p'; do
    sed "$change" live > "$mi"
    reject plan home data srv
    reject apply "$token" home data srv
done
for extra in '0:8 / /srv' '0:8 / /srv/sub' '179:2 / /other'; do
    cp live "$mi"
    echo "5 1 $extra rw - ext4 unknown rw" >> "$mi"
    reject plan home data srv
done
cp live "$mi"
touch fixture/mismatch
reject plan home data srv
rm fixture/mismatch
mkdir fixture/mnt/srv
echo keep > fixture/mnt/srv/file
reject apply "$token" home data srv
[ "$(cat fixture/mnt/srv/file)" = keep ]
rm -r fixture/mnt/srv
ln -s missing fixture/mnt/srv
reject plan home data srv
rm fixture/mnt/srv
cmp before fixture/etc/fstab
plan home data srv
sh check apply "$token" home data srv > out
cmp live "$mi"
grep -Fxq '# rockpi4 mounts home data srv' fixture/etc/fstab
cmp fixture/srv/file fixture/mnt/srv/file
[ "$(cat fixture/mnt/home/later)" = persistent ]
[ "$(cat fixture/mnt/data/old)" = untouched ]
[ ! -s log ] && [ -d fixture/empty ] || exit 1
awk 'done {print} /^# rockpi4 end$/ {done=1}' fixture/etc/fstab > after
cmp trailing after
[ "$(grep -c '^/dev/mmcblk0p2 ' fixture/etc/fstab)" = 1 ]
if grep -q '^UUID=' fixture/etc/fstab; then exit 1; fi
sed -i 's/019b2cea/119b2cea/' fixture/identity
reject status
reset; mkdir fixture/disk
mkdir fixture/data
echo contents > fixture/data/file
plan data
touch fixture/late
cp fixture/etc/fstab before
reject apply "$token" data
cmp fixture/etc/fstab before
cmp fixture/data/file fixture/disk/data/file
reset; mkdir fixture/disk
echo '2 1 0:8 / /mnt rw - tmpfs tmpfs rw' >> fixture/proc/self/mountinfo
reject plan home
reset; mkdir fixture/disk
mkdir -p fixture/proc/23
echo '111-222 r-xp 00000000 00:00 13 /home/me' > fixture/proc/23/maps
reject plan home
reset; mkdir fixture/disk
sed -i 's/mmcblk0/mmcblk1/g' fixture/identity bin/mount
mv fixture/sys/class/block/mmcblk0p2 fixture/sys/class/block/mmcblk1p2
chmod 755 fixture/root
reject plan root
chmod 700 fixture/root
if [ "$(id -u)" = 0 ]; then
    chown 0:87 fixture/root
    reject plan root
    chown 0:0 fixture/root
fi
plan root
sh check apply "$token" root > out
for side in fixture/root fixture/disk/root; do
    [ "$(stat -c %u:%g:%a "$side")" = "$(id -u):$(id -g):700" ]
done
mv fixture/mnt fixture/empty; mv fixture/disk fixture/mnt
cat >> "$mi" <<'EOF'
2 1 179:2 / /mnt rw,nodev,nosuid - ext4 /dev/mmcblk1p2 rw
3 1 179:2 /root /root rw,nodev,nosuid - ext4 /dev/mmcblk1p2 rw
EOF
chmod 750 fixture/root fixture/mnt/root
reject plan root home
chmod 700 fixture/root fixture/mnt/root
if [ "$(id -u)" = 0 ]; then
    for ids in 77:0 0:87; do
        chown "$ids" fixture/root fixture/mnt/root
        reject plan root home
    done
    chown 0:0 fixture/root fixture/mnt/root
fi
plan root home
grep -q '/mnt/root /root none bind' fixture/etc/fstab
grep -Fxq '/dev/mmcblk1p2 /mnt ext4 nodev,nosuid 0 0' fixture/etc/fstab
sed -i 's/mmcblk1/mmcblk0/g' bin/mount
for bad in fstab alias uuid label nested parent active foreign busy malformed symlink symlinkdisk occupied special sourcebusy writable invalid hardlinked unsafe omitted; do
    reset; mkdir fixture/disk
    case $bad in
        fstab) echo 'tmpfs /home tmpfs defaults 0 0' >> fixture/etc/fstab;;
        alias) echo 'tmpfs //home/ tmpfs defaults 0 0' >> fixture/etc/fstab;;
        uuid) echo "UUID=$uuid /elsewhere ext4 defaults 0 2" >> fixture/etc/fstab;;
        label) echo 'LABEL=ROCKDATA /elsewhere ext4 defaults 0 2' >> fixture/etc/fstab;;
        nested) echo 'tmpfs /home/me tmpfs defaults 0 0' >> fixture/etc/fstab;;
        parent) touch fixture/mnt/.hidden;;
        active) echo '2 1 0:8 / /home/me rw - tmpfs tmpfs rw' >> fixture/proc/self/mountinfo;;
        foreign) echo '2 1 179:2 / /elsewhere rw - ext4 UUID=other rw' >> fixture/proc/self/mountinfo;;
        busy) mkdir -p fixture/proc/123/fd; ln -s /home/me fixture/proc/123/cwd;;
        malformed) echo '# rockpi4 end' >> fixture/etc/fstab;;
        symlink) rmdir fixture/home; ln -s root fixture/home;;
        symlinkdisk) ln -s missing fixture/disk/home;;
        occupied) mkdir fixture/disk/home; echo old > fixture/disk/home/.secret;;
        special) mkfifo fixture/home/pipe;;
        sourcebusy) mkdir -p fixture/proc/123/fd; ln -s /home/.log fixture/proc/123/fd/1;;
        writable) chmod 777 fixture/disk;;
        invalid) echo garbage > fixture/identity;;
        hardlinked) touch fixture/home/file; ln fixture/home/file fixture/other;;
        unsafe) chmod 777 fixture/home;;
        omitted) sed -i 's/ .*//' fixture/identity;;
    esac
    : > log
    cp fixture/etc/fstab before
    reject plan home || exit 1
    cmp fixture/etc/fstab before
    if grep -q rw log; then exit 1; fi
done
reset; mkdir fixture/disk
echo 'tmpfs /home tmpfs defaults 0 0' >> fixture/etc/fstab
reject plan home
reset; mkdir fixture/disk
touch fixture/home/.private
ln -s missing fixture/home/.broken
if [ "$(id -u)" = 0 ] && chown 77:87 fixture/home/.private 2>/dev/null; then
    plan home
    sh check apply "$token" home > out
    [ "$(stat -c %u:%g fixture/disk/home/.private)" = 77:87 ]
    [ "$(readlink fixture/disk/home/.broken)" = missing ]
fi
reset; mkdir fixture/disk
mkdir -p fixture/proc/10
ln -s absent fixture/proc/10/exe
cat > bin/readlink <<'EOF'
#!/bin/sh
if [ "${2-$1}" = proc/10/exe ]; then
    printf 'readlink: proc/10/exe: cannot read link: %s\n' "$READ_ERROR" >&2
    exit 1
fi
exec "$REAL_READLINK" "$@"
EOF
REAL_READLINK=$(command -v readlink); export REAL_READLINK
chmod +x bin/readlink
export READ_ERROR='No such file or directory'
printf 'Kthread:\t0\n' > fixture/proc/10/status
reject plan srv
printf 'Kthread:\t1\n' > fixture/proc/10/status
for READ_ERROR in 'Permission denied' 'Input/output error' ''; do reject plan srv; done
READ_ERROR='No such file or directory'
sh check plan srv > out
grep -q '^CONFIRM ' out
rm -rf fixture/proc/10 bin/readlink
for name in var var/lib var/log .. /home 'home srv' '*'; do reject plan "$name"; done
reject plan srv srv
plan srv
printf '#!/bin/sh\nif [ "$1" = -a ]; then mkdir "$3"; touch "$3/partial"; exit 1; fi\nexec /bin/cp "$@"\n' > bin/cp; chmod +x bin/cp
cp fixture/etc/fstab before
reject apply "$token" srv
cmp fixture/etc/fstab before
[ -d fixture/disk ]
[ ! -e fixture/disk/srv ]
echo 'mounts: offline checks passed'
