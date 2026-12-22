#!/bin/sh
# Disposable, unprivileged Alpine only. No loop devices or real mount operations.
set -eu
cd "$(dirname "$0")"
[ "$(id -u)" != 0 ] || exit 1
src=$(pwd)/create-partition
helper=$(pwd)/media
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
cd "$t"
# Redirect the copy's fixed paths, shorten the protected-region read, and
# substitute kernel interfaces that regular files cannot provide.
sed -e 's@/sys/@./sys/@g;s@/proc/@./proc/@g;s@/run/@./run/@g;s@"${selected@".${selected@' \
    -e 's/\[ -b /[ -f /g;s/iflag=direct/iflag=fullblock/g;s/count=1024 /count=20 /g' \
    -e 's@proc\./sys@proc/sys@g;s@d=/dev/@d=./dev/@;s@ PATH=.*@ PATH="$PATH"@;s/1024+0/20+0/;s/\$(id -u)/0/g' \
    -e 's@/usr/libexec/rockpi4/media@sh ./helper@' "$src" > backend
sed -e 's@^cd /$@cd .@;s@ PATH=.*@ PATH="$PATH"@;s/\[ -b /[ -f /g' "$helper" > helper
mkdir -p run dev etc/apk proc/self proc/device-tree proc/sys/kernel/random bin
printf 'radxa,rockpi4b-plus\0radxa,rockpi4\0rockchip,rk3399\0' > proc/device-tree/compatible
echo test-boot > proc/sys/kernel/random/boot_id
printf 'Radxa ROCK Pi 4B+\0' > proc/device-tree/model
echo 3.25.1 > etc/alpine-release
echo 'Filename Type Size Used Priority' > proc/swaps
cat > bin/stat <<'EOF'
#!/bin/sh
case "$*" in
*'0x%t 0x%T'*) for f do :; done; sed 's/^/0x/;s/:/ 0x/' "ids/${f##*/}";;
*%t:%T*) for f do :; done; cat "ids/${f##*/}";;
*) exec busybox stat "$@";;
esac
EOF
chmod +x bin/stat
fixture() {
    rm -rf dev/* media sys ids
    mkdir ids
    b=mmcblk$1; d=dev/$b; s=sys/block/$b; m=./media/${b}p1
    touch dev/loop0; echo 7:0 > ids/loop0
    mkdir -p "$s/device" "$s/queue" "$s/holders" "$s/${b}p1/holders" sys/block/loop0/loop "$m/apks/aarch64" "$m/boot"
    echo "$2" > "$s/device/type"; echo 0123456789abcdef0123456789abcdef > "$s/device/cid"
    echo 2359296 > "$s/size"; echo 512 > "$s/queue/logical_block_size"; echo 0 > "$s/ro"
    echo 32768 > "$s/${b}p1/start"; echo 2064384 > "$s/${b}p1/size"
    echo 1 > "$s/${b}p1/partition"; echo 179:0 > "$s/dev"; echo 179:1 > "$s/${b}p1/dev"
    echo b3:0 > "ids/$b"; echo b3:1 > "ids/${b}p1"; touch "${d}p1"
    echo "alpine_repo=$m/apks" > proc/cmdline; echo "$m/apks" > etc/apk/repositories
    echo "$m/boot/modloop-rockpi4" > sys/block/loop0/loop/backing_file; echo 7:0 > sys/block/loop0/dev
    echo dummy > "$m/boot/modloop-rockpi4"; echo index > "$m/apks/aarch64/APKINDEX.tar.gz"; touch "$m/apks/.boot_repository"
    echo 'alpine-rock-pi-4b-plus-3.25.1 123' > "$m/.alpine-release"
    echo '3 0 0:4 / / rw - tmpfs rootfs rw' > proc/self/mountinfo
    echo "1 0 179:1 / $m ro,relatime - vfat /${d}p1 ro" >> proc/self/mountinfo
    echo '2 0 7:0 / /.modloop ro - squashfs /dev/loop0 ro' >> proc/self/mountinfo
    sed -i 's@\./media/@/media/@g' proc/cmdline proc/self/mountinfo etc/apk/repositories sys/block/loop0/loop/backing_file
    truncate -s 1152M "$d"
    printf '\200\000\000\000\014\000\000\000\000\200\000\000\000\200\037\000' | dd of="$d" bs=1 seek=446 conv=notrunc status=none
    printf '\125\252' | dd of="$d" bs=1 seek=510 conv=notrunc status=none
}
run() { PATH="$t/bin:$PATH" sh backend "$@" >out; }
plan() {
    run plan || { echo 'eligible plan failed'; exit 1; }
    token=$(tail -1 out | cut -d' ' -f2)
    [ "$(tail -1 out)" = "CONFIRM $token" ] && [ "${#token}" = 64 ] || { echo 'missing final confirmation token'; exit 1; }
    grep -q ROCKDATA out
}
reject() {
    if run "$@" 2>err || grep -q '^CONFIRM ' out; then echo "unexpected success: $*"; exit 1; fi
    [ ! -e formatted ]
}
cat > bin/partx <<'EOF'
#!/bin/sh
set -eu
[ "$*" = '--add --nr 2:2 ./dev/mmcblk0' ]
x=sys/block/mmcblk0/mmcblk0p2
mkdir -p "$x/holders"
echo 179:2 > "$x/dev"; echo 2 > "$x/partition"
echo 2097152 > "$x/start"; echo 262144 > "$x/size"
echo b3:2 > ids/mmcblk0p2; touch dev/mmcblk0p2
case ${fault-} in
    node) echo b3:1 > ids/mmcblk0p2;;
    start) echo 1 > "$x/start";;
    loader) printf x | dd of=dev/mmcblk0 bs=1 seek=32768 conv=notrunc status=none;;
    fat) printf x | dd of=dev/mmcblk0 bs=1 seek=16777217 conv=notrunc status=none;;
    mbr) printf x | dd of=dev/mmcblk0 bs=1 seek=220 conv=notrunc status=none;;
    holder) touch "$x/holders/busy";;
    mount) echo '3 0 179:2 / /mnt rw - ext4 /dev/foo rw' >> proc/self/mountinfo;;
esac
EOF
cat > bin/mkfs.ext4 <<'EOF'
#!/bin/sh
for target do :; done
[ "$target" = ./dev/mmcblk0p2 ] || exit 1
echo "$*" > formatted
EOF
cat > bin/blkid <<'EOF'
#!/bin/sh
[ "$1" != --version ] || { echo 'blkid from util-linux'; exit 0; }
[ -f formatted ] || exit 2
printf 'TYPE=ext4\nLABEL=ROCKDATA\n'
EOF
chmod +x bin/*
fixture 1 SD
plan
fixture 0 MMC
plan
chmod -x bin/partx
reject plan
chmod +x bin/partx
reject apply wrong
reject apply "$token" extra
printf x | dd of="$d" bs=1 seek=16777217 conv=notrunc status=none
reject apply "$token"
fixture 0 MMC
echo 1123456789abcdef0123456789abcdef > "$s/device/cid"
reject apply "$token"
fixture 0 MMC
run apply "$token" || { echo 'valid apply failed'; exit 1; }
grep -q -- '-L ROCKDATA' formatted
[ "$(od -An -tx1 -v -j 470 -N 8 "$d" | tr -d ' \n')" = 0000200000000400 ]
run plan
grep -qi 'already provisioned' out
if grep -q '^CONFIRM ' out; then echo 'already provisioned plan issued confirmation'; exit 1; fi
rm formatted
reject apply "$token"
for fault in node start loader fat mbr holder mount; do
    export fault
    fixture 0 MMC
    reject apply "$token"
    [ -e "${d}p2" ]
done
unset fault
for bad in gpt backup mbr other p2 node holder swap modloop repo rw root short badid type geom stale board; do
    fixture 0 MMC
    case $bad in
        gpt) printf 'EFI PART' | dd of="$d" bs=512 seek=1 conv=notrunc status=none;;
        backup) printf 'EFI PART' | dd of="$d" bs=512 seek=2359295 conv=notrunc status=none;;
        mbr) printf x | dd of="$d" bs=1 seek=454 conv=notrunc status=none;;
        other) printf x | dd of="$d" bs=1 seek=478 conv=notrunc status=none;;
        p2) printf x | dd of="$d" bs=1 seek=462 conv=notrunc status=none;;
        node) touch "${d}p2";;
        holder) touch "$s/${b}p1/holders/busy";;
        swap) echo busy >> proc/swaps;;
        modloop) echo wrong > sys/block/loop0/loop/backing_file;;
        repo) echo wrong > etc/apk/repositories;;
        rw) sed -i 's/ro,/rw,/' proc/self/mountinfo;;
        root) echo 'root=/dev/other' >> proc/cmdline;;
        short) truncate -s 1M "$d";;
        badid) echo b3:9 > "ids/$b";;
        type) echo SD > "$s/device/type";;
        geom) echo 1 > "$s/${b}p1/size";;
        stale) touch "${d}p3";;
        board) echo wrong > proc/device-tree/compatible;;
    esac
    reject plan
    reject apply "$token"
    echo 'Filename Type Size Used Priority' > proc/swaps
done
echo 'partition fixtures passed'
