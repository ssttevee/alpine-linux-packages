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
if [ "$scenario" = emmc ] || [ -f changed ]; then echo 'mmcblk0p1 /media/mmcblk0p1'; else echo 'mmcblk1p1 /media/mmcblk1p1'; fi
EOF
cat > bin/dialog <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> prompts
case $* in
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
    gpt*) echo 'GPT detected: inspecting LBA 1 and 7999999'
          echo 'Backup GPT: LBA 7999967..7999999 (33 sectors)';;
    unexpected) echo 'unrecognized layout';;
    refused) echo 'digest mismatch' >&2; exit 1;;
esac
if [ "$#" = 1 ]; then echo 'CHECK ONLY: no write requested'; exit; fi
case $scenario in
    failed) exit 1;;
    missing) exit 0;;
    gptok) echo 'BACKUP GPT CLEARED and verified';;
esac
echo "READBACK VERIFIED: $sha"
EOF
chmod +x bin/*
export scenario
for scenario in ok gptok emmc cancel badhash refused unexpected decline wrongcid gptcancel gptbad p2 latep2 mbrp2 gptp2 changeboot changecid failed missing gptmissing ext005 ext017 ext205; do
    : > calls; : > prompts; : > approvals
    echo "$cid" > sys/block/mmcblk0/device/cid
    rm -f changed sys/class/block/mmcblk0p2 dev/mmcblk0p2
    dd if=/dev/zero of=dev/mmcblk0 bs=512 count=34 2>/dev/null
    case $scenario in
        ext*) printf "\\${scenario#ext}" | dd of=dev/mmcblk0 bs=1 seek=450 conv=notrunc 2>/dev/null;;
        p2) touch sys/class/block/mmcblk0p2;;
        mbrp2) printf x | dd of=dev/mmcblk0 bs=1 seek=466 conv=notrunc 2>/dev/null;;
        gptp2) printf x | dd of=dev/mmcblk0 bs=1 seek=1152 conv=notrunc 2>/dev/null;;
    esac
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
echo 'installer mock tests passed'
