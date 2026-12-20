#!/bin/sh
set -eu
cd "$(dirname "$0")"
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
sed -e "s|^cd /$|cd '$t'|" -e 's|^config=.*|config=./config|' -e 's|^owner=.*|owner='"$(id -u)"':'"$(id -g)"'|' -e 's|stat -c|./fake-stat -c|g' check-mounts > "$t/check"
cd "$t"
mkdir -p proc/self sys/class/block/mmcblk0p2 home root data srv mnt
chmod 700 root
printf '179:2\n' >sys/class/block/mmcblk0p2/dev
printf '#!/bin/sh\ncat state\n' >config; chmod +x config
printf 'mmcblk0p1 /media/mmcblk0p1 /dev/mmcblk0p2 11111111-2222-3333-4444-555555555555\nSelected: home root srv data\n' >state
for n in home root srv data; do mkdir "mnt/$n"; done
cat >fake-stat <<'EOF'
#!/bin/sh
if [ ! -f mismatch ]; then set -- "$1" "$2" "${3#mnt/}"; fi
exec stat "$@"
EOF
chmod +x fake-stat
mi=proc/self/mountinfo
cat > valid <<'EOF'
35 2 0:31 / / rw,relatime - tmpfs tmpfs rw
46 35 179:2 / /mnt rw,nosuid,nodev,relatime - ext4 /dev/mmcblk0p2 rw
47 35 179:2 /home /home rw,nosuid,nodev,relatime - ext4 /dev/mmcblk0p2 rw
48 35 179:2 /data /data rw,nosuid,nodev,relatime - ext4 /dev/mmcblk0p2 rw
49 35 179:2 /root /root rw,nosuid,nodev,relatime - ext4 /dev/mmcblk0p2 rw
50 35 179:2 /srv /srv rw,nosuid,nodev,relatime - ext4 /dev/mmcblk0p2 rw
EOF
reject() { if sh check >out 2>&1; then echo "unexpected success: $1"; exit 1; fi; }
cp valid "$mi"; sh check >out; grep -q '/home: verified' out
for change in '2d' '3d' '4d' '5d' '6d' '3s|/home |/srv |' '4s|179:2|179:1|' '5s|rw,|ro,|' '6s|rw$|ro|' '2s|ext4|tmpfs|' '3s|nosuid,||' '4s|mmcblk0|mmcblk1|' '5p' '3s|/home /home|/home /home/nested|'; do
 sed "$change" valid >"$mi"; reject "$change"
done
cp valid "$mi"; echo '51 47 0:40 / /home/sub rw - tmpfs tmpfs rw' >>"$mi"; reject nested
cp valid "$mi"; chmod 755 root; reject permissions; chmod 700 root
touch mismatch; reject mismatch; rm mismatch
printf 'mmcblk0p1 /media/mmcblk0p1 /dev/mmcblk0p2 fixture\nSelected: none\n' >state; reject none
printf 'Selected: none\n' >state; reject missing
printf '#!/bin/sh\nexit 1\n' >config; reject device
echo 'active mount checks passed'
