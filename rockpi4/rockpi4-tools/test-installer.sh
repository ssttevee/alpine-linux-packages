#!/bin/sh
# Run only against fixtures: redirect every absolute helper/device path.
set -eu
cd "$(dirname "$0")"
w=$(mktemp -d)
trap 'rm -rf "$w"' EXIT
w=$(cd "$w" && pwd)
sed -e "s|^cd /\$|cd '$w'|" -e "s|PATH=/usr|PATH=$w/bin:/usr|" \
    -e "s|TMPDIR=/run|TMPDIR=$w|" -e "s|/usr/libexec/rockpi4|$w/bin|g" installer > "$w/ui"
! grep -q '/usr/libexec/rockpi4' "$w/ui" || exit 1
grep -Fqx "cd '$w'" "$w/ui"
cd "$w"
mkdir -p bin dev sys/block/mmcblk0/device sys/block/mmcblk1/device sys/class/block
export cid=123456789abcdef0123456789abcdef0 sha=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
printf '%s\n' "$cid" > sys/block/mmcblk0/device/cid
printf '%032d\n' 1 > sys/block/mmcblk1/device/cid
echo 8000000 > sys/block/mmcblk0/size
echo MOCK > sys/block/mmcblk0/device/name
dd if=/dev/zero of=dev/mmcblk0 bs=512 count=34 2>/dev/null
cat > bin/id <<'EOF'
#!/bin/sh
echo 0
EOF
cat > bin/media <<'EOF'
#!/bin/sh
[ "$*" = boot ] || exit 1
echo boot >> boots
if [ "$(wc -l < boots)" -eq 3 ]; then
    case $scenario in
        finalp2) touch dev/mmcblk0p2;;
        finalcid) printf '%032d\n' 2 > sys/block/mmcblk0/device/cid;;
        finalboot) touch changed;;
        gptmultilate) printf x | dd of=dev/mmcblk0 bs=1 seek=1080 conv=notrunc status=none;;
        gptmultikernel) echo 10 > sys/block/mmcblk0/mmcblk0p2/size;;
    esac
fi
if [ "$scenario" = emmc ] || [ -f changed ]; then echo 'mmcblk0p1 /media/mmcblk0p1'; else echo 'mmcblk1p1 /media/mmcblk1p1'; fi
EOF
cat > bin/dialog <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> prompts
case $* in
    *--textbox*) cat "$5" >> prompts;;
    *--inputbox*ERASE*)
        echo erase >> approvals
        case $scenario in gptmulticancel) exit 1;; gptmultibad) echo no;; *) echo 'ERASE EXISTING';; esac;;
    *--inputbox*SHA256*)
        case $scenario in cancel) exit 255;; badhash) echo bad;; *) echo "$sha";; esac;;
    *--defaultno*--yesno*backup*)
        echo backup >> approvals
        [ "$scenario" != decline ] || exit 1;;
    *--inputbox*CLEAR*)
        echo clear >> approvals
        case $scenario in gptcancel) exit 1;; gptbad) echo no;; *) echo 'CLEAR GPT';; esac;;
    *--inputbox*CID*)
        echo confirm >> approvals
        case $scenario in
            wrongcid) echo 0000; exit;;
            changeboot) touch changed;;
            latep2) touch dev/mmcblk0p2;;
            changecid) printf '%032d\n' 2 > sys/block/mmcblk0/device/cid;;
        esac
        echo "$cid";;
esac
exit 0
EOF
cat > bin/install-emmc.sh <<'EOF'
#!/bin/sh
echo "$*" >> calls
echo "Target: /dev/mmcblk0 MOCK CID=$cid"
echo '256+0 records in' >&2
echo '256+0 records out' >&2
case $scenario in
    gptmultinoreport) ;;
    gpt*) echo 'GPT detected: inspecting LBA 1 and 7999999'
          echo 'Backup GPT: LBA 7999967..7999999 (33 sectors)';;
    unexpected) echo 'unrecognized layout';;
    refused) echo 'digest mismatch' >&2; exit 1;;
esac
if [ "$scenario" = gptmultiduring ]; then
    printf x | dd of=dev/mmcblk0 bs=1 seek=440 conv=notrunc status=none
fi
if [ "$#" = 1 ]; then echo 'CHECK ONLY: no write requested'; exit; fi
case $scenario in
    failed) exit 1;;
    missing) exit 0;;
    gptok|gptmulti*) echo 'BACKUP GPT CLEARED and verified';;
esac
echo "READBACK VERIFIED: $sha"
EOF
chmod +x bin/*
export scenario
# Sparse regular file: paired GPT, two 1024-sector partitions. Header and
# array CRC32s precomputed independently for this exact binary fixture.
put() { printf '%b' "$2" | dd of=dev/mmcblk0 bs=1 seek="$1" conv=notrunc status=none; }
paired() {
    truncate -s $((8000000 * 512)) dev/mmcblk0
    last='\377\021\172\000'; mirror='\337\021\172\000'
    put 450 "\356\0\0\0\1\0\0\0$last"
    put 510 '\125\252'
    for base in 2 7999967; do
        if [ "$base" = 2 ]; then
            h=512; self='\1\0\0\0'; other=$last; array='\2\0\0\0'; crc='\133\172\123\170'
        else
            h=$((7999999 * 512)); self=$last; other='\1\0\0\0'; array=$mirror; crc='\033\331\005\263'
        fi
        put "$h" "EFI PART\0\0\1\0\134\0\0\0$crc"
        put $((h+24)) "$self"; put $((h+32)) "$other"
        put $((h+40)) '\042'; put $((h+48)) '\336\021\172'; put $((h+56)) d
        put $((h+72)) "$array"; put $((h+80)) '\200\0\0\0\200\0\0\0\207\155\113\320'
        p=$((base*512))
        put "$p" t; put $((p+16)) '\1'; put $((p+32)) '\0\010'; put $((p+40)) '\377\013'
        put $((p+128)) t; put $((p+144)) '\2'; put $((p+160)) '\0\020'; put $((p+168)) '\377\023'
    done
    for i in 1 2; do
        dir=sys/block/mmcblk0/mmcblk0p$i
        mkdir "$dir"; ln -s "../../block/mmcblk0/mmcblk0p$i" sys/class/block/
        echo "$i" > "$dir/partition"; echo $((2048*i)) > "$dir/start"; echo 1024 > "$dir/size"
    done
}
reset_fixture() {
    : > calls; : > prompts; : > approvals; : > boots
    echo "$cid" > sys/block/mmcblk0/device/cid
    rm -rf changed sys/class/block/mmcblk0p* sys/block/mmcblk0/mmcblk0p* dev/mmcblk0p*
    dd if=/dev/zero of=dev/mmcblk0 bs=512 count=34 2>/dev/null
    case $scenario in
        ext*) printf "\\${scenario#ext}" | dd of=dev/mmcblk0 bs=1 seek=450 conv=notrunc 2>/dev/null;;
        gptmulti*) paired
            case $scenario in
                gptmultihybrid) put 466 '\203';;
                gptmultiext) put 450 '\005';;
                gptmultistale) put 1300 x;;
                gptmultiextra) touch dev/mmcblk0p3;;
                gptmultimissing) rm sys/class/block/mmcblk0p2;;
                gptmultistart) echo 4000 > sys/block/mmcblk0/mmcblk0p2/start;;
                gptmultimbr) put 440 x;;
                gptmultisingle) dd if=/dev/zero of=dev/mmcblk0 bs=128 seek=9 count=1 conv=notrunc status=none;;
            esac;;
        p2) touch sys/class/block/mmcblk0p2;;
        mbrp2) printf x | dd of=dev/mmcblk0 bs=1 seek=466 conv=notrunc 2>/dev/null;;
        gptp2) printf x | dd of=dev/mmcblk0 bs=1 seek=1152 conv=notrunc 2>/dev/null;;
    esac
}
for scenario in ok gptok emmc cancel badhash refused unexpected decline wrongcid gptcancel gptbad p2 latep2 mbrp2 gptp2 changeboot changecid failed missing gptmissing ext005 ext017 ext205; do
    reset_fixture
    status=0; sh ui || status=$?
    echo "$scenario: status $status"
    case $scenario in
        ok|gptok|cancel|decline|gptcancel) [ "$status" = 0 ];;
        *) [ "$status" = 1 ];;
    esac
    case $scenario in
        emmc|cancel|badhash) [ ! -s calls ];;
        ok|gptok|failed|missing|gptmissing)
            extra=; expect='backup confirm '
            case $scenario in gpt*) extra=' --clear-backup-gpt'; expect='backup clear confirm ';; esac
            [ "$(tr '\n' ' ' < approvals)" = "$expect" ]
            [ "$(cat calls)" = "$sha
$sha --write $cid$extra" ]
            case $scenario in
                ok|gptok) grep -Fq "READBACK VERIFIED: $sha" prompts;;
                *) grep -Fq 'Keep SD inserted' prompts;;
            esac;;
        *) [ "$(cat calls)" = "$sha" ];;
    esac
done
cli() {
    expected=$1; shift
    reset_fixture
    status=0; sh ui "$@" </dev/null >out 2>err || status=$?
    echo "$scenario: CLI $1 status $status (expected $expected)"
    [ "$status" = "$expected" ] && [ ! -s prompts ] || { cat err; exit 1; }
    if [ "$expected" != 0 ]; then [ -s err ]; [ ! -s out ]; fi
}
scenario=ok
cli 0 check "$sha"
[ "$(cat calls)" = "$sha" ]
grep -Fq "CID=$cid" out
grep -Fq "$sha" out
grep -Fxq 'CHECK ONLY: no write requested' out
cli 0 write "$sha" "$cid" --backup-confirmed
[ "$(cat calls)" = "$sha
$sha --write $cid" ]
grep -Fxq "READBACK VERIFIED: $sha" out
invalid() { cli 2 "$@"; [ ! -s calls ]; [ ! -s boots ]; }
invalid --yes
invalid check bad
invalid check "$sha" --yes
invalid write "$sha" "$cid"
invalid write "$sha" "$cid" --yes
invalid write "$sha" "$cid" --backup-confirmed --yes
invalid write "$sha" "$cid" --clear-backup-gpt --backup-confirmed
invalid write "$sha" "$cid" --backup-confirmed --clear-backup-gpt --yes
invalid write "$sha" "A${cid#?}" --backup-confirmed
invalid write "A${sha#?}" "$cid" --backup-confirmed
cli 1 write "$sha" "a${cid#?}" --backup-confirmed
! grep -q -- --write calls || exit 1
cli 1 write "$sha" "$cid" --backup-confirmed --clear-backup-gpt
[ "$(cat calls)" = "$sha" ]
scenario=gptok
cli 0 check "$sha"
grep -Fxq 'Backup GPT: LBA 7999967..7999999 (33 sectors)' out
cli 1 write "$sha" "$cid" --backup-confirmed
[ "$(cat calls)" = "$sha" ]
cli 0 write "$sha" "$cid" --backup-confirmed --clear-backup-gpt
[ "$(cat calls)" = "$sha
$sha --write $cid --clear-backup-gpt" ]
grep -Fxq 'Backup GPT cleared and verified: yes' out
for scenario in emmc refused unexpected p2 mbrp2 gptp2 ext005 finalp2 finalboot finalcid failed missing gptmissing; do
    set -- write "$sha" "$cid" --backup-confirmed
    case $scenario in gpt*) set -- "$@" --clear-backup-gpt;; esac
    case $scenario in
        final*|failed|missing|gptmissing) ;;
        *) cli 1 check "$sha"; ! grep -q -- --write calls || exit 1;;
    esac
    cli 1 "$@"
    case $scenario in
        failed|missing|gptmissing) grep -Fq 'Keep SD inserted' err;;
        emmc) [ ! -s calls ];;
        *) [ "$(cat calls)" = "$sha" ];;
    esac
done
scenario=gptmulti
cli 1 check "$sha"
cli 0 check "$sha" --erase-existing
[ "$(cat calls)" = "$sha" ]
grep -Fxq 'p1 start=2048 sectors=1024' out
grep -Fxq 'p2 start=4096 sectors=1024' out
token=$(sed -n 's/^LAYOUT_SHA256=//p' out)
# Independent known answer: versioned CID/size/image digest line followed
# by the complete PMBR, primary header/array and backup array/header.
[ "$token" = 0427499a7061be19c7cfa3e3eebc4bc7735aae70544dc4914a153b877eb13397 ]
cli 0 check "$sha" --erase-existing "$token"
cli 1 check "$sha" --erase-existing "$sha"
grep -q 'Layout SHA256 mismatch' err
invalid check "$sha" --erase-existing bad
invalid write "$sha" "$cid" --backup-confirmed --erase-existing
invalid write "$sha" "$cid" --backup-confirmed --erase-existing bad
invalid write "$sha" "$cid" --backup-confirmed --clear-backup-gpt --erase-existing "$token"
cli 1 write "$sha" "$cid" --backup-confirmed --clear-backup-gpt
[ "$(cat calls)" = "$sha" ]
set -- write "$sha" "$cid" --backup-confirmed --erase-existing "$token"
cli 1 "$@"
grep -q 'GPT clearance authorization' err
[ "$(cat calls)" = "$sha" ]
cli 0 "$@" --clear-backup-gpt
[ "$(cat calls)" = "$sha
$sha --write $cid --clear-backup-gpt" ]
for scenario in gptmultihybrid gptmultiext gptmultistale gptmultiextra gptmultimissing gptmultistart gptmultisingle gptmultinoreport gptmultiduring; do
    cli 1 check "$sha" --erase-existing
    case $scenario in
        *hybrid) grep -q 'in the MBR' err;;
        *ext) grep -q 'Extended MBR' err;;
        *noreport) grep -q 'validated paired GPT' err;;
        *during) grep -q 'Partition table changed' err;;
        *) grep -q 'matching sysfs' err;;
    esac
done
for scenario in gptmultilate gptmultikernel gptmultimbr; do
    cli 1 "$@" --clear-backup-gpt
    [ "$(cat calls)" = "$sha" ]
    case $scenario in
        *late) grep -q 'Partition table changed' err;;
        *kernel) grep -q 'matching sysfs' err;;
        *mbr) grep -q 'Layout SHA256 mismatch' err;;
    esac
done
for scenario in gptmulti gptmulticancel gptmultibad; do
    reset_fixture
    status=0; sh ui || status=$?
    grep -Fxq 'p2 start=4096 sectors=1024' prompts
    case $scenario in
        gptmulti)
            [ "$status" = 0 ]
            [ "$(tr '\n' ' ' < approvals)" = 'backup erase clear confirm ' ]
            [ "$(cat calls)" = "$sha
$sha --write $cid --clear-backup-gpt" ];;
        *) [ "$(cat calls)" = "$sha" ]; [ "$(tr '\n' ' ' < approvals)" = 'backup erase ' ]
           if [ "$scenario" = gptmulticancel ]; then [ "$status" = 0 ]; else [ "$status" = 1 ]; fi;;
    esac
done
echo 'installer mock tests passed'
