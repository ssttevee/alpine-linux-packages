#!/bin/sh
set -eu
cd "$(dirname "$0")"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export t
mkdir -p "$t/bin"
mkdir -p "$t/proc"
echo '/dev/mmcblk0p1 /media/mmcblk0p1 vfat ro 0 0' > "$t/proc/mounts"
unset stock
if [ "${1:-}" = --stock ]; then
	stock=$(command -v setup-lbu)
	export stock
fi
mkdir -p "$t/etc/lbu" "$t/etc/apk" "$t/media/mmcblk0p1" "$t/copy/etc"
sed -e "s|^base=$|base=$t|" -e "s|^helpers=/usr/libexec/rockpi4$|helpers=$t/bin|" alpine-cli > "$t/cli"
grep -Fxq "base=$t" "$t/cli"
grep -Fxq "helpers=$t/bin" "$t/cli"
cat > "$t/mock" <<'MOCK'
#!/bin/sh
set -eu
name=${0##*/}
echo "$name $*" >> "$t/log"
if read -r input; then echo 'unexpected stdin' >> "$t/log"; exit 1; fi
case "$name $*" in
'media boot')
	[ ! -e "$t/committed" ] || exit 1
	if [ -e "$t/probed" ] && [ "${drift:-}" = entry ]; then echo '/dev/other /media/mmcblk0p1 vfat ro' >> "$t/etc/fstab"; fi
	if [ -e "$t/probed" ] && [ -n "${changed:-}" ]; then echo "$changed"; exit 0; fi
	: > "$t/probed"
	echo "${boot-mmcblk0p1 /media/mmcblk0p1}"; exit "${media_rc:-0}";;
'blkid -p -o export /dev/mmcblk0p1')
	printf '%b\n' "${tags-TYPE=vfat\nUUID=ABCD-0123}"; exit "${probe_rc:-0}";;
'blkid -c /dev/null -t UUID=ABCD-0123 -o device')
	printf '%b\n' "${matches-/dev/mmcblk0p1}"; exit "${scan_rc:-0}";;
'blkid /dev/mmcblk0p1') echo '/dev/mmcblk0p1: UUID="ABCD-0123" TYPE="vfat"';;
'setup-lbu mmcblk0p1')
	[ -z "${skip:-}" ] || exit 0
	if [ -n "${stock:-}" ] && [ -z "${bad_row:-}" ]; then
		ROOT="$t/" exec "$stock" "$@"
	fi
	echo "LBU_MEDIA=$1" > "$t/etc/lbu/lbu.conf"
	if ! awk -v mp="/media/$1" '$2==mp && NF>=3 {found=1} END {exit !found}' "$t/etc/fstab"; then
		printf '%s\n' "${bad_row:-UUID=ABCD-0123 /media/$1 vfat noauto,ro 0 0}" >> "$t/etc/fstab"
	fi;;
'setup-apkcache /media/mmcblk0p1/cache')
	[ -z "${skip:-}" ] || exit 0
	mkdir -p "$t$1"; ln -sf "$1" "$t/etc/apk/cache";;
'hostname ')
	if [ -e "$t/status" ] && [ "${drift:-}" = host ]; then echo other; else echo board; fi;;
'lbu status mmcblk0p1')
	touch "$t/status"
	if [ "${drift:-}" = fstab ]; then echo '# changed' >> "$t/etc/fstab"; fi
	echo 'M etc/example'; exit "${status_rc:-0}";;
'lbu commit mmcblk0p1')
	file=$t/media/$2/board.apkovl.tar.gz
	cp "$t/etc/fstab" "$t/copy/etc/fstab"
	case ${result:-} in
		failed) exit 1;;
		missing) exit 0;;
		changed) touch "$t/committed";;
		corrupt) echo bad > "$file"; exit 0;;
		omitted) tar czf "$file" -C "$t" log; exit $?;;
		stale) echo '# stale' >> "$t/copy/etc/fstab";;
	esac
	tar czf "$file" -C "$t/copy" etc/fstab;;
'lbu include -l')
	if [ -e "$t/status" ] && [ "${drift:-}" = policy ]; then echo home; fi
	echo "${included:-}"; exit "${policy_rc:-0}";;
'lbu exclude -l') echo "${excluded:-}"; exit "${policy_rc:-0}";;
*) exit 99;;
esac
MOCK
chmod +x "$t/mock"
for cmd in media blkid lbu hostname setup-apkcache setup-lbu; do ln -s ../mock "$t/bin/$cmd"; done
run() {
	rm -f "$t/probed" "$t/status" "$t/committed" "$t/media/mmcblk0p1/board.apkovl.tar.gz"
	: > "$t/log"
	rc=0
	printf 'no prompts\n' | sh "$t/cli" "$@" > "$t/out" 2>&1 || rc=$?
	if grep -q 'unexpected stdin' "$t/log"; then exit 1; fi
}
fail() { cat "$t/out" "$t/log" >&2; exit 1; }
ok() { run "$@"; [ "$rc" = 0 ] || fail; }
reject() { run "$@"; [ "$rc" = 1 ] || fail; }
expect() { grep -Fq -- "$1" "$t/${2:-out}" || fail; }
no_write() { if grep -E '^setup-|^lbu commit' "$t/log"; then fail; fi; }
for included in home /srv/logs mnt/root './/home/user' 'h*' '..' '/'; do
	included=$included reject policy home srv
	expect 'LBU policy'
done
unset included
for excluded in etc /etc/fstab 'etc/*'; do excluded=$excluded reject policy; done
unset excluded
policy_rc=1 reject policy home
included='homework
root/.ssh' ok policy home srv
for key in LBU_BACKUPDIR DELETEOLDCONFIGS DRYRUN ENCRYPTION; do
	echo "$key=yes" > "$t/etc/lbu/lbu.conf"
	reject policy home
	[ ! -s "$t/log" ] || fail
done
echo '# ENCRYPTION=$DEFAULT_CIPHER' > "$t/etc/lbu/lbu.conf"
ok policy home
mkdir -p "$t/etc/apk/protected_paths.d/lbu.list"
reject policy home
rmdir "$t/etc/apk/protected_paths.d/lbu.list"
mp=/media/mmcblk0p1
echo '# unrelated' > "$t/etc/fstab"
ok lbu setup --yes; expect 'Configured: mmcblk0p1'; expect 'UUID=ABCD-0123' etc/fstab
if [ -n "${stock:-}" ]; then expect 'blkid /dev/mmcblk0p1' log; fi
ok lbu setup --yes; no_write; expect 'Already configured'
for matches in '' /dev/mmcblk1p1 '/dev/mmcblk0p1\n/dev/mmcblk1p1'; do
	matches=$matches reject lbu setup --yes; no_write
done
unset matches
for tags in 'TYPE=vfat' 'TYPE=ext4\nUUID=ABCD-0123' 'TYPE=vfat\nUUID=ABCD-0123\nUUID=ABCD-0123' 'TYPE=vfat\nUUID=ABCD-0123\nTYPE=ext4'; do
	tags=$tags reject lbu setup --yes; no_write
done
unset tags
scan_rc=1 reject lbu setup --yes; no_write
probe_rc=1 reject lbu setup --yes; no_write
echo "/dev/mmcblk0p1 $mp vfat ro 0 0" > "$t/etc/fstab"
ok lbu setup --yes; no_write; expect 'Already configured'
: > "$t/etc/lbu/lbu.conf"
ok lbu setup --yes; expect 'setup-lbu mmcblk0p1' log
: > "$t/etc/lbu/lbu.conf"
: > "$t/etc/fstab"
for invalid in 0000-0000 ZZZZ-0000 012-34567 ABCD0123; do
	tags="TYPE=vfat\nUUID=$invalid" reject lbu setup --yes; no_write
	if grep -q '^blkid -c' "$t/log"; then fail; fi
done
matches='/dev/mmcblk0p1\n/dev/mmcblk1p1' reject lbu setup --yes; no_write
drift=entry reject lbu setup --yes; no_write
echo "#/dev/mmcblk0p1 $mp vfat ro" > "$t/etc/fstab"
reject lbu setup --yes; no_write
for row in "/dev/mmcblk1p1 $mp vfat ro" "/dev/mmcblk0p1 $mp ext4 ro" \
	"/dev/mmcblk0p1 $mp vfat ro\n/dev/mmcblk1p1 $mp/ ext4 defaults 0 0" \
	"/dev/other /media//mmcblk0p1 ext4 ro" "/dev/other /media/./mmcblk0p1 ext4 ro" \
	"/dev/other /media/other/../mmcblk0p1 ext4 ro" \
	"UUID=ABCD-0124 $mp vfat ro" "/dev/mmcblk0p1 $mp" \
	"/dev/mmcblk0p1 $mp vfat ro\n/dev/mmcblk0p1 $mp vfat ro"; do
	printf '%b\n' "$row" > "$t/etc/fstab"
	reject lbu setup --yes; no_write; expect fstab
	echo LBU_MEDIA=mmcblk0p1 > "$t/etc/lbu/lbu.conf"
	reject lbu setup --dry-run; no_write; expect fstab
	: > "$t/etc/fstab"
	bad_row=$(printf '%b' "$row") reject lbu setup --yes; expect 'setup-lbu mmcblk0p1' log; expect fstab
	: > "$t/etc/lbu/lbu.conf"
done
printf '%s\n' '# rockpi4 mounts home srv' "# /dev/other $mp ext4 ro" "/dev/other ${mp}0 ext4 ro" > "$t/etc/fstab"
for op in lbu apk-cache; do
	for args in 'setup' 'setup --yes --dry-run' 'status --yes' '--yes setup'; do
		run "$op" $args; [ "$rc" = 2 ] || fail; no_write
	done
	media_rc=1 reject "$op" setup --yes; no_write
	boot='mmcblk1p1 /media/mmcblk0p1' reject "$op" setup --yes; no_write
	changed='mmcblk1p1 /media/mmcblk1p1' reject "$op" setup --yes; no_write
	ok "$op" setup --dry-run; no_write; expect mmcblk0p1
	skip=1 reject "$op" setup --yes
	ok "$op" setup --yes
	case $op in
		lbu) expect 'setup-lbu mmcblk0p1' log;;
		apk-cache) expect 'setup-apkcache /media/mmcblk0p1/cache' log; expect 'apk cache download';;
	esac
	ok "$op" setup --yes; no_write; expect 'Already configured'
done
ok apk-cache status; expect /media/mmcblk0p1/cache; no_write
rm "$t/etc/apk/cache"; mkdir "$t/etc/apk/cache"
reject apk-cache setup --yes; no_write
ok lbu status; expect 'M etc/example'; no_write
status_rc=1 reject lbu status; expect 'lbu status failed'
ok lbu commit --dry-run; expect advisory; no_write
for drift in fstab host policy; do drift=$drift reject lbu commit --yes; no_write; done
unset drift
included='h*' reject lbu commit --yes; no_write
excluded=etc/fstab reject lbu commit --yes; no_write
changed='mmcblk1p1 /media/mmcblk1p1' reject lbu commit --yes; no_write
for result in failed missing corrupt omitted stale changed; do
	result=$result reject lbu commit --yes; expect 'lbu commit mmcblk0p1' log
done
unset result
status_rc=1 ok lbu commit --yes; expect 'lbu status failed'; expect 'Verified /etc/fstab'
mkdir "$t/etc/lbu/pre-package.d"; touch "$t/etc/lbu/pre-package.d/custom"
reject lbu commit --dry-run; no_write
echo "alpine-cli fixture tests passed${stock:+ with $stock}"
