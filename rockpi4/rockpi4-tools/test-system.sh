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
if PATH="$d" /bin/sh ./system-menu hostname; then exit 1; fi
echo 'Alpine system menu fixtures passed'
