#!/bin/sh
set -eu
cd "$(dirname "$0")"
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
export d
cat > "$d/dialog" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$d/ui"
case " $* " in
	*' --menu '*)
		[ ! -f "$d/seen" ] || exit 1
		: > "$d/seen"
		printf '%s\n' "$choice"; exit "${cancel:-0}";;
	*' --inputbox '*) printf '%s\n' "$answer"; exit "${reject:-0}";;
	*' --msgbox '*) exit 0;;
	*) exit 2;;
esac
EOF
cat > "$d/action" <<'EOF'
#!/bin/sh
printf '%s:%s\n' "${0##*/}" "$#" >> "$d/actions"
exit "${result:-0}"
EOF
printf '%s\n' '#!/bin/sh' 'echo "${uid:-0}"' > "$d/id"
chmod +x "$d/dialog" "$d/action" "$d/id"
for name in hostname interfaces timezone ntp sshd apkrepos; do
	ln -s action "$d/setup-$name"
done
ln -s action "$d/lbu"
run() {
	rm -f "$d/seen"
	: > "$d/ui"; : > "$d/actions"
	PATH="$d" choice=$1 answer=${2-} /bin/sh ./system-menu
}
for name in hostname interfaces timezone ntp sshd apkrepos; do
	run "$name" RUN
	[ "$(cat "$d/actions")" = "setup-$name:0" ]
	grep -q "Type RUN to launch setup-$name" "$d/ui"
	grep -q 'lbu status' "$d/ui"
	case $name in interfaces|sshd) grep -q 'disconnect' "$d/ui";; esac
	run "$name" no
	[ ! -s "$d/actions" ]
done
cancel=255 run hostname RUN
[ ! -s "$d/actions" ]
reject=1 run interfaces RUN
[ ! -s "$d/actions" ]
uid=1000 run sshd RUN
[ ! -s "$d/actions" ]; grep -q root "$d/ui"
result=7 run ntp RUN
grep -q 'status 7' "$d/ui"
if run 'hostname; lbu commit' RUN; then exit 1; fi
[ ! -s "$d/actions" ]
rm "$d/setup-ntp"
run ntp RUN
[ ! -s "$d/actions" ]; grep -q 'setup-ntp is unavailable' "$d/ui"
# Redirect the tested copy's fixed configuration path; no production test overrides.
cp system-menu "$d/system-menu"
awk '
 /^etc=\/etc$/ {print "etc=$d/etc"; n++; next}
 /^rootdir=$/ {print "rootdir=$d"; next}
 /env -i PATH=/ {print "\t/usr/bin/env -i PATH=\"$d\" d=\"$d\" uid=\"${uid-0}\" broken=\"${broken-}\" noop=\"${noop-}\" \"$@\""; next}
 {print} END {exit n != 1}' system-cli > "$d/system-cli"
chmod +x "$d/system-cli"
mkdir "$d/etc"
cat > "$d/setup-hostname.mock" <<'EOF'
#!/bin/sh
echo SECRET >&2
[ -z "${name-}${ZONE-}${ROOT-}${LIBDIR-}" ] || exit 1
if read -r line; then exit 1; fi
[ "$#" = 1 ] || exit 1
echo "${0##*/}:$1" >> "$d/actions"
[ "${result:-0}" = 0 ] || exit 7
printf '%s\n' "$1" > "$d/etc/hostname"
EOF
chmod +x "$d/setup-hostname.mock"
mv "$d/setup-hostname.mock" "$d/setup-hostname"
ln -s "$(command -v cat)" "$d/cat"
cli() {
	: > "$d/ui"; : > "$d/actions"
	PATH="$d" /bin/sh "$d/system-menu" "$@" > "$d/out" 2>&1 <<EOF || return $?
not an answer
EOF
	[ ! -s "$d/ui" ]
}
reject_cli() {
	if cli "$@"; then exit 1; fi
	[ ! -s "$d/ui" ] && [ ! -s "$d/actions" ] || exit 1
	if grep -q SECRET "$d/out"; then exit 1; fi
}
for spec in 'ssh openssh sshd' 'ssh dropbear dropbear' 'ntp busybox ntpd' 'ntp chrony chronyd' 'ntp openntpd openntpd'; do
	set -- $spec
	reject_cli "$1" setup "$2"
	reject_cli "$1" setup "$2" --yes --dry-run
	reject_cli "$1" setup SECRET --yes
	cli "$1" setup "$2" --dry-run
	grep -qw "$3" "$d/out"
	[ ! -s "$d/actions" ]
	if [ "$1" = ssh ]; then grep -q disconnect "$d/out"; fi
done
reject_cli ssh setup busybox --yes
reject_cli ntp setup openssh --yes
reject_cli hostname
reject_cli hostname set test
reject_cli hostname set '-bad' --yes
reject_cli hostname set 'SECRET; lbu commit' --yes
reject_cli hostname set test --yes --dry-run
uid=1000 reject_cli hostname set test --yes
cli hostname set board-1 --dry-run
grep -q 'board-1' "$d/out"
[ ! -s "$d/actions" ]
name=bad ROOT=bad LIBDIR=bad ZONE=bad cli hostname set board-1 --yes
[ "$(cat "$d/actions")" = 'setup-hostname:board-1' ]
if grep -q SECRET "$d/out"; then exit 1; fi
cli hostname set board-1 --yes
[ ! -s "$d/actions" ]
if result=7 cli hostname set other --yes; then exit 1; fi
if grep -q SECRET "$d/out"; then exit 1; fi
rm "$d/setup-timezone"
cat > "$d/setup-timezone" <<'EOF'
#!/bin/sh
[ "$#" = 2 ] && [ "$1" = -i ] && [ -z "${ZONE-}" ] || exit 1
echo "setup-timezone:$*" >> "$d/actions"
echo "/usr/share/zoneinfo/$2" > "$d/etc/localtime"
EOF
printf '%s\n' '#!/bin/sh' 'cat "$1"' > "$d/readlink"
chmod +x "$d/setup-timezone" "$d/readlink"
reject_cli timezone set ../SECRET --yes
reject_cli timezone set none --yes
reject_cli timezone set /etc/passwd --yes
cli timezone set Europe/Paris --dry-run
[ ! -s "$d/actions" ]
ZONE=bad cli timezone set Europe/Paris --yes
[ "$(cat "$d/actions")" = 'setup-timezone:-i Europe/Paris' ]
cli timezone set Europe/Paris --yes
[ ! -s "$d/actions" ]
mkdir -p "$d/etc/runlevels/default" "$d/etc/runlevels/boot"
cat > "$d/rc-service" <<'EOF'
#!/bin/sh
echo SECRET >&2
case $2 in
	status) [ -z "${broken-}" ] || exit 32; [ -f "$d/$1.running" ] || exit 3;;
	start|stop)
		echo "service:$*" >> "$d/actions"
		[ -z "${noop-}" ] || exit 0
		if [ "$2" = start ]; then : > "$d/$1.running"; else rm "$d/$1.running"; fi;;
	*) exit 1;;
esac
EOF
cat > "$d/rc-update" <<'EOF'
#!/bin/sh
echo "update:$*" >> "$d/actions"
file=$d/etc/runlevels/$3/$2
case $1 in add) ln -s "$d/etc/init.d/$2" "$file";; del) rm "$file";; *) exit 1;; esac
EOF
chmod +x "$d/rc-service" "$d/rc-update"
for cmd in ln rm; do ln -s "$(command -v "$cmd")" "$d/$cmd"; done
mkdir -p "$d/etc/init.d" "$d/usr/sbin" "$d/bin"
ln -s /bin/busybox "$d/bin/busybox"
cat > "$d/apk" <<'EOF'
#!/bin/sh
echo SECRET >&2
[ -z "${MOCK-}${resp-}${APK_ROOT-}${RC_SVCNAME-}${NTPD_OPTS-}${ROOT-}${LIBDIR-}" ] || exit 7
if read -r line; then exit 7; fi
case $1 in
	info) [ "$2" = -e ] || exit 7; [ -f "$d/pkg.$3" ]; exit $?;;
	add) [ "$2" = --interactive=no ] || exit 7;;
	*) exit 7;;
esac
echo "apk:$*" >> "$d/actions"
[ "$noop" != apk ] || exit 0
shift 2
for p do
	: > "$d/pkg.$p"
	case $p in
		busybox) ln -s "$d/bin/busybox" "$d/usr/sbin/ntpd";;
		openssh-server) ln -s /bin/sh "$d/usr/sbin/sshd";;
		chrony) ln -s /bin/sh "$d/usr/sbin/chronyd";;
		dropbear) ln -s /bin/sh "$d/usr/sbin/dropbear";;
		openntpd) ln -sf "$d/action" "$d/usr/sbin/ntpd";;
		openssh-server-common-openrc) ln -s /bin/sh "$d/etc/init.d/sshd";;
		busybox-openrc) ln -s /bin/sh "$d/etc/init.d/ntpd";;
		chrony-openrc) ln -s /bin/sh "$d/etc/init.d/chronyd";;
		*-openrc) ln -s /bin/sh "$d/etc/init.d/${p%-openrc}";;
		*) exit 7;;
	esac
done
EOF
chmod +x "$d/apk"
uid=1000 reject_cli ssh setup openssh --yes
for spec in 'ssh openssh sshd openssh-server openssh-server-common-openrc' \
	'ssh dropbear dropbear dropbear dropbear-openrc' 'ntp busybox ntpd busybox busybox-openrc' \
	'ntp chrony chronyd chrony chrony-openrc' 'ntp openntpd openntpd openntpd openntpd-openrc'; do
	set -- $spec
	rm -f "$d"/pkg.* "$d/etc/init.d/"* "$d/usr/sbin/"*
	MOCK=bad resp=bad APK_ROOT=bad RC_SVCNAME=bad NTPD_OPTS=bad cli "$1" setup "$2" --yes
	grep -Fxq "apk:add --interactive=no $4 $5" "$d/actions"
	grep -Fxq "service:$3 start" "$d/actions"
	grep -Fxq "update:add $3 default" "$d/actions"
	if grep -q SECRET "$d/out"; then exit 1; fi
	cli "$1" setup "$2" --yes
	[ ! -s "$d/actions" ]
	cli "$1" disable --yes
	grep -Fxq "service:$3 stop" "$d/actions"
	grep -Fxq "update:del $3 default" "$d/actions"
	cli "$1" enable --yes
	grep -Fxq "service:$3 start" "$d/actions"
	cli "$1" disable --yes
done
rm -f "$d"/pkg.* "$d/etc/init.d/"* "$d/usr/sbin/"*
seed() { noop='' "$d/apk" add --interactive=no "$@" 2>/dev/null; }
seed openssh-server openssh-server-common-openrc busybox busybox-openrc
: > "$d/sshd.running"
reject_cli ssh setup dropbear --yes
rm "$d/sshd.running"
ln -s "$d/etc/init.d/ntpd" "$d/etc/runlevels/default/ntpd"
reject_cli ntp setup chrony --yes
reject_cli ntp setup openntpd --yes
mv "$d/etc/runlevels/default/ntpd" "$d/etc/runlevels/boot/"
reject_cli ntp setup chrony --yes
rm "$d/etc/runlevels/boot/ntpd"
ln -s /dev/null "$d/etc/runlevels/default/ntpd"
reject_cli ntp setup busybox --yes
rm "$d/etc/runlevels/default/ntpd"
if noop=apk cli ssh setup dropbear --yes; then exit 1; fi
[ "$(cat "$d/actions")" = 'apk:add --interactive=no dropbear dropbear-openrc' ]
cli ntp setup chrony --yes
cli ntp enable --yes
[ ! -s "$d/actions" ]
: > "$d/ntpd.running"
reject_cli ntp disable --yes
rm "$d/ntpd.running"
cli ntp disable --yes
grep -Fxq 'service:chronyd stop' "$d/actions"
check_idle() {
	for flag in --dry-run --yes; do
		cli "$1" disable "$flag" || { cat "$d/out"; exit 1; }
		grep -q 'Already configured' "$d/out"
		[ ! -s "$d/actions" ]
		reject_cli "$1" enable "$flag"
	done
	uid=1000 reject_cli "$1" disable --yes
	broken=1 reject_cli "$1" disable --yes
}
check_idle ntp
cli ssh setup dropbear --yes
cli ssh disable --yes
grep -Fxq 'service:dropbear stop' "$d/actions"
check_idle ssh
rm "$d/etc/init.d/dropbear" "$d/usr/sbin/dropbear" "$d/pkg.dropbear"*
rm "$d/etc/init.d/chronyd" "$d/usr/sbin/chronyd" "$d/pkg.chrony"*
cli ntp setup openntpd --yes
cli ntp disable --yes
reject_cli ntp setup busybox --yes
cli ntp enable --yes
grep -Fxq 'service:openntpd start' "$d/actions"
cli ntp disable --yes
rm "$d/pkg.openntpd"* "$d/etc/init.d/openntpd" "$d/usr/sbin/ntpd"
ln -s "$d/bin/busybox" "$d/usr/sbin/ntpd"
rm "$d/usr/sbin/sshd"
reject_cli ssh setup openssh --yes
ln -s /bin/sh "$d/usr/sbin/sshd"
net=$d/etc/init.d/networking
boot=$d/etc/runlevels/boot/networking
cp "$d/action" "$net"
for target in "$d/missing" /dev/null; do
	ln -s "$target" "$boot"
	reject_cli network disable --yes
	rm "$boot"
done
: > "$boot"
reject_cli network enable --yes
rm "$boot"
ln -s "$net" "$d/etc/runlevels/default/networking"
reject_cli network enable --yes
rm "$d/etc/runlevels/default/networking"
for topic in ssh ntp network; do
	level=default
	case $topic in ssh) svc=sshd;; ntp) svc=ntpd;; network) svc=networking; level=boot;; esac
	reject_cli "$topic" enable
	reject_cli "$topic" 'SECRET' --yes
	reject_cli "$topic" enable ignored --yes
	broken=1 reject_cli "$topic" enable --yes
	cli "$topic" enable --dry-run
	[ ! -s "$d/actions" ]
	case $topic in ssh|network) grep -q disconnect "$d/out";; esac
	cli "$topic" enable --yes
	grep -Fxq "update:add $svc $level" "$d/actions"
	grep -Fxq "service:$svc start" "$d/actions"
	if grep -q SECRET "$d/out"; then exit 1; fi
	cli "$topic" enable --yes
	[ ! -s "$d/actions" ]
	cli "$topic" disable --yes
	grep -Fxq "update:del $svc $level" "$d/actions"
	grep -Fxq "service:$svc stop" "$d/actions"
	cli "$topic" disable --yes
	[ ! -s "$d/actions" ]
done
for spec in 'ssh sshd default' 'ntp ntpd default' 'network networking boot'; do
	set -- $spec
	link=$d/etc/runlevels/$3/$2
	if noop=1 cli "$1" enable --yes; then exit 1; fi
	[ "$(cat "$d/actions")" = "service:$2 start" ] || { cat "$d/actions"; exit 1; }
	[ ! -L "$link" ]
	cli "$1" enable --yes
	if noop=1 cli "$1" disable --yes; then exit 1; fi
	[ "$(cat "$d/actions")" = "service:$2 stop" ]
	[ -L "$link" ] && [ "$link" -ef "$d/etc/init.d/$2" ]
	cli "$1" disable --yes
done
for cmd in mkdir cmp; do ln -s "$(command -v "$cmd")" "$d/$cmd"; done
mkdir "$d/etc/apk"
echo '/media/boot/apks' > "$d/etc/apk/repositories"
echo 3.24.4 > "$d/etc/alpine-release"
reject_cli repositories add 'https://user:SECRET@example.org/' --yes
reject_cli repositories add testing --yes
for component in main community; do
	file=$d/etc/apk/repositories.d/rockpi4-$component.list
	cli repositories add "$component" --dry-run
	[ ! -e "$file" ]
	cli repositories add "$component" --yes
	[ "$(cat "$file")" = "https://dl-cdn.alpinelinux.org/alpine/v3.24/$component" ]
	cli repositories add "$component" --yes
	grep -q 'Already configured' "$d/out"
	cli repositories remove "$component" --dry-run
	[ -f "$file" ]
	cli repositories remove "$component" --yes
	[ ! -e "$file" ]
	cli repositories remove "$component" --yes
	echo SECRET > "$file"
	reject_cli repositories remove "$component" --yes
	reject_cli repositories add "$component" --yes
	[ "$(cat "$file")" = SECRET ]
done
[ "$(cat "$d/etc/apk/repositories")" = /media/boot/apks ]
echo 'Alpine system menu and CLI fixtures passed'
