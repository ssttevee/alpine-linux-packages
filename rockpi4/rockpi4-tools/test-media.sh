#!/bin/sh
# Offline only: substitute the filesystem anchor, node predicate and probes
# in a private copy. Never run the installed helper against host devices.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sed -e 's|^cd /$|cd root|' -e 's/\[ -b /[ -f /g' \
    -e 's|stat -Lc|./stat -Lc|g; s|blkid -|./blkid -|g' media > "$tmp/check"
grep -qx 'cd root' "$tmp/check"
cd "$tmp"
mkdir root
cd root
cat > stat <<'EOF'
#!/bin/sh
[ "$1 $2" = '-Lc 0x%t 0x%T' ] || exit 1
cat "$3.id"
EOF
chmod +x stat
node() {
    mkdir -p "sys/block/$1"
    : > "dev/$2"
    printf '%s:%s\n' "$3" "$4" > "sys/block/$1/dev"
    printf '0x%x 0x%x\n' "$3" "$4" > "dev/$2.id"
}
fixture() {
    rm -rf sys dev media proc etc
    disk=mmcblk$1; part=${disk}p1; mp=/media/$part
    mkdir -p etc/apk proc/self proc/device-tree dev "media/$part/apks/aarch64" \
        "media/$part/boot" "sys/block/$disk/device" sys/block/loop3/loop
    printf 'Radxa ROCK Pi 4B+\000' > proc/device-tree/model
    echo 3.25.1 > etc/alpine-release
    printf '# local\n%s/apks\nhttps://example.org/main\n' "$mp" > etc/apk/repositories
    echo "quiet alpine_repo=$mp/apks" > proc/cmdline
    : > "media/$part/apks/.boot_repository"
    echo index > "media/$part/apks/aarch64/APKINDEX.tar.gz"
    echo modules > "media/$part/boot/modloop-rockpi4"
    echo "$mp/boot/modloop-rockpi4" > sys/block/loop3/loop/backing_file
    if [ "$1" = 0 ]; then echo MMC; else echo SD; fi > "sys/block/$disk/device/type"
    n=$((32 * $1))
    node "$disk" "$disk" 179 "$n"
    node "$disk/$part" "$part" 179 "$((n+1))"
    sys=sys/block/$disk
    mkdir "$sys/queue"
    echo 512 > "$sys/queue/logical_block_size"
    echo 2359296 > "$sys/size"
    echo 32768 > "$sys/$part/start"
    echo 2064384 > "$sys/$part/size"
    echo 1 > "$sys/$part/partition"
    node loop3 loop3 7 3
    cat > proc/self/mountinfo <<EOF
1 0 0:4 / / rw - tmpfs rootfs rw
2 1 179:$((n+1)) / $mp ro,relatime - vfat /dev/$part ro,errors=remount-ro
3 1 7:3 / /.modloop ro,relatime - squashfs /dev/loop3 ro
EOF
}
cd ..
expect() {
    want=$1; shift
    if sh check "$@" > out 2> err; then status=0; else status=$?; fi
    if [ "$want" = reject ]; then
        if [ "$status" = 1 ] && [ ! -s out ]; then return; fi
    elif [ "$status" = 0 ] && printf '%s\n' "$want" | cmp - out; then return
    fi
    echo "failure (${bad:-valid}): expected $want ($*), status $status" >&2
    cat out err >&2
    exit 1
}
for num in 0 1; do
    cd root; fixture "$num"; cd ..
    expect "$part $mp" boot
done
expect reject boot extra
expect reject unknown
for bad in board release repo mirror marker index cmdline repeated root fst mount source writable shadow loop backing disk node partition competing looprw; do
    cd root; fixture 0
    case $bad in
        board) echo other > proc/device-tree/model;;
        release) rm etc/alpine-release;;
        repo) echo /media/mmcblk1p1/apks >> etc/apk/repositories;;
        mirror) echo http://example.org/main >> etc/apk/repositories;;
        marker) rm "media/$part/apks/.boot_repository";;
        index) rm "media/$part/apks/aarch64/APKINDEX.tar.gz";;
        cmdline) echo alpine_repo=/media/mmcblk1p1/apks > proc/cmdline;;
        repeated) echo "alpine_repo=$mp/apks alpine_repo=$mp/apks" > proc/cmdline;;
        root) sed -i 's/tmpfs/ext4/' proc/self/mountinfo;;
        fst) sed -i 's/vfat/ext4/' proc/self/mountinfo;;
        mount) sed -i 's/179:1/179:2/' proc/self/mountinfo;;
        source) sed -i 's|dev/mmcblk0|dev/mmcblk1|' proc/self/mountinfo;;
        writable) sed -i '2s/ro,/rw,/' proc/self/mountinfo;;
        shadow) sed -i '2p' proc/self/mountinfo;;
        competing) echo '4 1 179:33 / /media/mmcblk1p1 ro - vfat /dev/mmcblk1p1 ro' >> proc/self/mountinfo;;
        looprw) sed -i '3s/ro,/rw,/' proc/self/mountinfo;;
        loop) sed -i 's/7:3/7:0/' proc/self/mountinfo;;
        backing) echo /media/mmcblk1p1/boot/modloop-rockpi4 > sys/block/loop3/loop/backing_file;;
        disk) echo SD > "sys/block/$disk/device/type";;
        node) echo '0xb3 0x2' > "dev/$part.id";;
        partition) echo 2 > "sys/block/$disk/$part/partition";;
    esac
    cd ..; expect reject boot
done
unset bad
cd root
cat > blkid <<'EOF'
#!/bin/sh
case "$*" in
    '-p -o export dev/mmcblk'[01]p2) cat "$4.tags";;
    '-c /dev/null -t UUID='*' -o device')
        grep -Fqx "$4" selected || exit 1
        cat matches;;
    *) exit 1;;
esac
EOF
chmod +x blkid
uuid=019b2cea-e40a-4ab3-a941-6412876232d7
with_data() {
    fixture "$1"
    data=${disk}p2
    node "$disk/$data" "$data" 179 "$((n+2))"
    echo 2 > "sys/block/$disk/$data/partition"
    echo 2097152 > "$sys/$data/start"
    echo 262144 > "$sys/$data/size"
    printf 'LABEL=ROCKDATA\nUUID=%s\nTYPE=ext4\n' "$uuid" > "dev/$data.tags"
    echo "UUID=$uuid" > selected
    echo "/dev/$data" > matches
}
cd ..
for num in 0 1; do
    cd root; with_data "$num"; cd ..
    expect "$part $mp /dev/$data $uuid"
    echo 1 > "root/$sys/$data/size"
    expect "$part $mp /dev/$data $uuid"
done
for bad in loader shifted short overlap block small missing-size malformed overflow; do
    cd root; with_data 0
    case $bad in
        loader) echo 64 > "$sys/$part/start";;
        shifted) echo 32769 > "$sys/$part/start";;
        short) echo 2064383 > "$sys/$part/size";;
        overlap) echo 2064385 > "$sys/$part/size";;
        block) echo 4096 > "$sys/queue/logical_block_size";;
        small) echo 2097151 > "$sys/size";;
        missing-size) rm "$sys/size";;
        malformed) echo 2359296x > "$sys/size";;
        overflow) echo 18446744073711910912 > "$sys/size";;
    esac
    cd ..; expect reject boot; expect reject
done
for bad in loader overlap gap no-start no-size empty zero negative padded malformed overflow past-end; do
    cd root; with_data 1
    case $bad in
        loader) echo 64 > "$sys/$data/start";;
        overlap) echo 2097151 > "$sys/$data/start";;
        gap) echo 2097153 > "$sys/$data/start"; echo 262143 > "$sys/$data/size";;
        no-start) rm "$sys/$data/start";;
        no-size) rm "$sys/$data/size";;
        empty) : > "$sys/$data/size";;
        zero) echo 0 > "$sys/$data/size";;
        negative) echo -1 > "$sys/$data/size";;
        padded) echo 010 > "$sys/$data/size";;
        malformed) echo 1+1 > "$sys/$data/size";;
        overflow) echo 18446744073709551617 > "$sys/$data/size";;
        past-end) echo 262145 > "$sys/$data/size";;
    esac
    cd ..; expect reject
done
for bad in absent foreign wrongnode wrongnumber ext3 label malformed duplicate missing ambiguous; do
    cd root; with_data 1
    case $bad in
        absent) rm "dev/$data";;
        foreign) mv "sys/block/$disk/$data" sys/block/other;;
        wrongnode) echo '0xb3 0x1' > "dev/$data.id";;
        wrongnumber) echo 1 > "sys/block/$disk/$data/partition";;
        ext3) sed -i s/ext4/ext3/ "dev/$data.tags";;
        label) sed -i s/ROCKDATA/ROCKDATA2/ "dev/$data.tags";;
        malformed) sed -i 's/019b2cea/019b2ceZ/' selected "dev/$data.tags";;
        duplicate) echo /dev/sda2 >> matches;;
        missing) : > matches;;
        ambiguous) echo "UUID=$uuid" >> "dev/$data.tags";;
    esac
    cd ..; expect reject
done
echo 'media fixtures passed'
