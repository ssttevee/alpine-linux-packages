#!/bin/sh
set -eu
cd "$(dirname "$0")"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export t
mkdir -p "$t/bin" "$t/etc/lbu" "$t/etc/apk" "$t/media/mmcblk0p1" "$t/copy/etc"
# Redirect installed helpers and configuration; never run real storage tools.
sed -e "s|^base=$|base=$t|" -e "s|^helpers=/usr/libexec/rockpi4$|helpers=$t/bin|" alpine-cli > "$t/bin/alpine-cli"
grep -Fxq "base=$t" "$t/bin/alpine-cli"
grep -Fxq "helpers=$t/bin" "$t/bin/alpine-cli"
chmod +x "$t/bin/alpine-cli"
sed -e "s|^helpers=/usr/libexec/rockpi4$|helpers=$t/bin|" \
    -e "s|^fstab=/etc/fstab|fstab=$t/etc/fstab|" rockpi-config > "$t/menu"
grep -Fxq "helpers=$t/bin" "$t/menu"
grep -Fxq "fstab=$t/etc/fstab" "$t/menu"
cat > "$t/mock" <<'MOCK'
#!/bin/sh
name=${0##*/}
if [ "$name" = dialog ]; then
	printf '%s\n' "$*" >> "$t/screens"
	case " $* " in
		*' --msgbox '*|*' --textbox '*) exit "${review_rc:-0}";;
	esac
	read -r reply || exit 1
	[ "$reply" != CANCEL ] || exit 1
	case $reply in COMMIT|APPLY|SETUP|ADOPT) touch "$t/confirmed";; esac
	case $reply:${drift:-} in
		SETUP:entry) echo '/dev/other /media/mmcblk0p1 vfat ro' >> "$t/etc/fstab";;
		COMMIT:yes) echo '# changed' >> "$t/etc/fstab";;
		COMMIT:link) mv "$t/etc/fstab" "$t/etc/original"; ln -s original "$t/etc/fstab";;
	esac
	case " $* " in
		*' --separate-output --checklist '*) printf '%s' "$reply" | tr ' ' '\n';;
		*) printf '%s' "$reply";;
	esac
	exit 0
fi
if [ "$name" = hostname ]; then
	if [ -f "$t/confirmed" ] && [ "${drift:-}" = host ]; then echo other; else echo board; fi
	exit 0
fi
printf '%s\n' "$name${*:+ $*}" >> "$t/log"
case "$name $*" in
	'blkid -p -o export /dev/mmcblk0p1') printf 'TYPE=vfat\nUUID=ABCD-0123\n';;
	'blkid -c /dev/null -t UUID=ABCD-0123 -o device') echo /dev/mmcblk0p1;;
	'setup-lbu mmcblk0p1')
		[ -z "${skip:-}" ] || exit 0
		echo "LBU_MEDIA=$1" > "$t/etc/lbu/lbu.conf"
		echo "UUID=${written_uuid:-ABCD-0123} /media/$1 vfat noauto,ro 0 0" >> "$t/etc/fstab";;
	'setup-apkcache /media/mmcblk1p1/cache')
		[ -z "${skip:-}" ] || exit 0
		mkdir -p "$t$1" && ln -s "$1" "$t/etc/apk/cache";;
	'rockpi-info ') echo 'Board details';;
	'interfaces status') echo "Selected: ${pins-none}"; exit "${rc:-0}";;
	'interfaces plan'*) echo 'Review pins'; echo 'CONFIRM TEST:123';;
	'adopt-plan plan') echo '# rockpi4 mounts home data'; echo 'CONFIRM ADOPT-0123456789abcdef';;
	'check-mounts ') echo 'Mount check result'; exit "${check_rc:-0}";;
	'lbu include -l')
		if [ -f "$t/confirmed" ] && [ -n "${late:-}" ]; then echo "$late"; fi
		echo "${included:-}"; exit "${policy_rc:-0}";;
	'lbu exclude -l') echo "${excluded:-}"; exit "${policy_rc:-0}";;
	'lbu status '*)
		echo "${pending_text-M etc/example}"; exit "${status_rc:-0}";;
	'lbu commit '*)
		file="$t/media/$2/$(hostname).apkovl.tar.gz"
		case ${result:-good} in
			failed) exit 1;;
			missing) exit 0;;
			corrupt) echo broken > "$file"; exit 0;;
			omitted) tar czf "$file" -C "$t" log; exit $?;;
		esac
		cp "$t/etc/fstab" "$t/copy/etc/fstab" || exit 1
		if [ "${result:-}" = stale ]; then printf '\n' >> "$t/copy/etc/fstab"; fi
		tar czf "$file" -C "$t/copy" etc/fstab;;
	'media boot')
		if [ -f "$t/confirmed" ] && [ "${drift:-}" = media ]; then echo 'mmcblk1p1 /media/mmcblk1p1'; exit 0; fi
		if [ -f "$t/probed" ] && [ -n "${changed:-}" ]; then echo "$changed"; exit 0; fi
		: > "$t/probed"
		echo "${boot-mmcblk0p1 /media/mmcblk0p1}"
		exit "${rc:-0}";;
	'configure-mounts status')
		echo 'Media identity'
		echo "Selected: ${selected-home srv}"
		exit "${rc:-0}";;
	'create-partition plan'|'configure-mounts plan '*)
		echo 'Review this preview'
		echo "${plan-CONFIRM TEST:123}"
		exit "${rc:-0}";;
esac
MOCK
chmod +x "$t/mock"
for cmd in dialog rockpi-info rockpi-pinout interfaces audio adopt-plan detach-plan installer system-menu media blkid create-partition configure-mounts check-mounts setup-lbu setup-apkcache lbu hostname; do
	ln -s ../mock "$t/bin/$cmd"
done
export PATH="$t/bin:$PATH"
run() {
	rm -f "$t/probed" "$t/confirmed" "$t/etc/fstab" "$t/media/mmcblk0p1/board.apkovl.tar.gz"
	echo '# rockpi4 mounts home srv' > "$t/etc/fstab"
	: > "$t/log"; : > "$t/screens"
	printf '%s\n' "$@" | sh "$t/menu"
}
expect() {
	grep -Fq -- "$1" "$t/${2:-log}" || { echo "Missing: $1" >&2; exit 1; }
}
sh "$t/menu" --help | grep -q 'Usage: rockpi-config' || { echo 'Missing plain help'; exit 1; }
run info exit
expect 'Storage & Persistence' screens
expect 'Alpine setup' screens
expect 'Board details' screens
run CANCEL
[ ! -s "$t/log" ]
no_write() {
	if grep -E ' apply|^setup-|^lbu commit' "$t/log"; then exit 1; fi
}
run storage inspect back exit
expect 'adopt-plan'
no_write
run storage adopt CANCEL back exit
expect 'adopt-plan plan'
no_write
run storage adopt ADOPT back exit
expect 'adopt-plan apply ADOPT-0123456789abcdef'
included='home/user' run storage adopt ADOPT back exit
no_write
echo 'CUSTOM=unsafe' > "$t/etc/lbu/lbu.conf"
run storage adopt ADOPT back exit
expect 'Unsupported lbu configuration' screens
no_write
rm "$t/etc/lbu/lbu.conf"
run storage detach back exit
expect 'detach-plan'
run storage install back exit
expect 'installer'
run system exit
expect 'system-menu'
no_write
run hardware pinout back exit
expect 'rockpi-pinout'
run hardware audio back exit
expect 'audio status'
run hardware silence CANCEL back exit
if grep -q 'audio silence' "$t/log"; then exit 1; fi
run hardware silence TEST back exit
expect 'audio silence'
pins='spi2 i2c2' run hardware interfaces 'i2c2 spi2' back exit
expect 'No changes' screens
no_write
pins='spi2 i2c2' run hardware interfaces 'i2c2 pwm0 spi2' OVERLAYS back exit
expect 'interfaces apply TEST:123 spi2 i2c2 pwm0'
pins=i2c7 run hardware interfaces '' CANCEL back exit
expect 'interfaces plan'
no_write
pins=unknown run hardware interfaces i2c2 OVERLAYS back exit
no_write
run hardware interfaces '../oops' OVERLAYS back exit
no_write
run storage verify back exit
expect 'verify Verify active mounts' screens
expect 'Active mounts' screens
expect 'Mount check result' screens
[ "$(cat "$t/log")" = check-mounts ]
check_rc=1 run storage verify back exit
expect 'Active mounts - failed' screens
expect 'Mount check result' screens
no_write
for code in 0 1 7; do
	: > "$t/screens"; : > "$t/log"
	actual=0
	output=$(check_rc=$code sh "$t/menu" --check) || actual=$?
	[ "$actual" = "$code" ] && [ "$output" = 'Mount check result' ] || exit 1
	[ ! -s "$t/screens" ]
	[ "$(cat "$t/log")" = check-mounts ]
done
sh "$t/menu" --help > "$t/help"
expect '--check' help
expect 'nonzero' help
expect 'no managed mounts' help
expect 'manual recovery' help
run storage partition CANCEL
expect 'create-partition plan'
expect 'Review this preview' screens
no_write
run storage partition WRONG
no_write
rc=1 run storage partition CREATE
no_write
plan='CONFIRM TEST:123
not eligible' run storage partition CREATE
no_write
run storage partition TEST:123
no_write
run storage partition CREATE
expect 'Type CREATE' screens
expect 'create-partition apply TEST:123'
selected='home data' run storage mounts CANCEL
expect '--separate-output --checklist' screens
expect 'home /home on root /root off srv /srv off data /data on' screens
no_write
selected=none run storage mounts 'root data' APPLY
expect 'home /home off root /root off srv /srv off data /data off' screens
expect 'configure-mounts apply TEST:123 root data'
for input in '' CANCEL 'root *' 'srv srv' ' '; do
	run storage mounts "$input" TEST:123
	expect 'Selected: home srv' screens
	[ "$(cat "$t/log")" = 'configure-mounts status' ]
done
for input in '' 'home root'; do
	selected='home data' run storage mounts "$input" APPLY
	expect 'offline migration' screens
	[ "$(cat "$t/log")" = 'configure-mounts status' ]
done
selected='data home' run storage mounts 'home root srv data' APPLY
expect 'configure-mounts apply TEST:123 data home root srv'
selected='data home' run storage mounts 'home data' APPLY
[ "$(cat "$t/log")" = 'configure-mounts status' ]
selected='' run storage mounts home APPLY
expect 'Mount status unavailable' screens
no_write
rc=1 run storage mounts home APPLY
no_write
run storage mounts 'home root srv data' CANCEL
expect 'configure-mounts plan home srv root data'
no_write
run storage mounts 'home srv data' TEST:123
no_write
run storage mounts 'home srv data' APPLY
expect 'Type APPLY' screens
expect 'best-effort' screens
expect 'write to RAM' screens
expect 'after reboot' screens
expect 'configure-mounts plan home srv data'
expect 'configure-mounts apply TEST:123 home srv data'
for op in setup-lbu setup-apkcache; do
	run alpine "$op" CANCEL
	expect 'media boot'
	expect 'may change configuration and storage' screens
	no_write
	review_rc=1 run alpine "$op" SETUP
	no_write
	drift=media run alpine "$op" SETUP
	expect 'Boot partition changed' screens
	no_write
	rc=1 run alpine "$op" SETUP
	no_write
	boot='mmcblk1p1 /media/mmcblk0p1' run alpine "$op" SETUP
	no_write
	changed='mmcblk1p1 /media/mmcblk1p1' run alpine "$op" SETUP
	no_write
done
skip=yes run alpine setup-lbu SETUP
expect 'setup verification failed' screens
drift=entry run alpine setup-lbu SETUP
expect 'Wrong /etc/fstab source' screens
no_write
written_uuid=ABCD-0124 run alpine setup-lbu SETUP
expect 'Wrong /etc/fstab UUID' screens
if grep -q 'Configured: mmcblk0p1' "$t/screens"; then exit 1; fi
run alpine setup-lbu SETUP
expect 'setup-lbu mmcblk0p1'
expect 'Configured: mmcblk0p1' screens
boot='mmcblk1p1 /media/mmcblk1p1' run alpine setup-apkcache SETUP
expect 'setup-apkcache /media/mmcblk1p1/cache'
expect '/etc/apk/repositories' screens
expect 'apk cache download' screens
expect 'lbu commit' screens
boot='mmcblk1p1 /media/mmcblk1p1' run alpine setup-apkcache SETUP
expect 'Already configured' screens
no_write
run alpine cache-status
expect 'Not configured for /media/mmcblk0p1/cache' screens
no_write
run alpine status
expect 'lbu status mmcblk0p1'
expect 'M etc/example' screens
no_write
for reply in CANCEL WRONG; do
	run alpine commit "$reply"
	expect 'M etc/example' screens
	expect 'lbu commit mmcblk0p1 writes /media/mmcblk0p1/board.apkovl.tar.gz' screens
	no_write
done
review_rc=1 run alpine commit COMMIT
no_write
pending_text='' run alpine commit COMMIT
expect 'lbu commit mmcblk0p1'
expect 'advisory' screens
expect 'Verified /etc/fstab' screens
expect 'after reboot' screens
status_rc=1 run alpine commit COMMIT
expect 'lbu status failed' screens
expect 'lbu commit mmcblk0p1'
for result in missing corrupt omitted stale failed; do
	export result
	run alpine commit COMMIT
	expect 'lbu commit mmcblk0p1'
	expect 'failed' screens
	if grep -q 'Verified /etc/fstab' "$t/screens"; then exit 1; fi
done
unset result
drift=yes run alpine commit COMMIT
no_write
expect '/etc/fstab changed' screens
for drift in host link media; do
	drift=$drift run alpine commit COMMIT
	no_write
done
unset drift
changed='mmcblk1p1 /media/mmcblk1p1' run alpine commit COMMIT
no_write
for path in home /srv/logs mnt/root './/home/user' 'h*'; do
	included=$path run alpine commit COMMIT
	expect 'LBU policy' screens
	no_write
done
for path in etc /etc/fstab 'etc/*'; do
	excluded=$path run alpine commit COMMIT
	expect 'LBU policy' screens
	no_write
done
included='root/.ssh' run storage mounts 'home root srv' APPLY
expect 'LBU policy' screens
no_write
excluded=etc/fstab run storage mounts 'home srv data' APPLY
expect 'LBU policy' screens
no_write
late='data/file' run storage mounts 'home srv data' APPLY
expect 'LBU policy' screens
no_write
late='home/file' run alpine commit COMMIT
no_write
policy_rc=1 run alpine commit COMMIT
no_write
included='root/.ssh
homework
etc/fstab' excluded=etc/other run alpine commit COMMIT
expect 'Verified /etc/fstab' screens
echo 'LBU_BACKUPDIR=/elsewhere' > "$t/etc/lbu/lbu.conf"
run alpine commit COMMIT
no_write
echo '# LBU_BACKUPDIR=' > "$t/etc/lbu/lbu.conf"
run alpine commit COMMIT
expect 'lbu commit mmcblk0p1'
echo 'rockpi-config mock menu tests passed'
