#!/bin/sh
set -eu
cd "$(dirname "$0")"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/etc/network" "$t/sys/class/net/eth0" "$t/bin"
file=$t/etc/network/interfaces
sed "s|^helpers=/usr/libexec/rockpi4$|helpers=$t/bin|" cli > "$t/cli"
grep -Fxq "helpers=$t/bin" "$t/cli"
sed -e "s|^base=$|base=$t|" -e 's/$(id -u)/0/' network-cli > "$t/bin/network-cli"
grep -Fxq "base=$t" "$t/bin/network-cli"
case ${1-} in
	--real) command -v setup-interfaces;;
	'') cat > "$t/bin/setup-interfaces" <<'EOF'
#!/bin/sh
set -eu
[ "$#" = 3 ] && [ "$1" = -i ] && [ "$2" = -p ] || exit 1
[ -z "${ROOT-}${LIBDIR-}${restart-}${WIFIOPTS-}${auto-}" ] || exit 1
root=$3
mkdir -p "$root/etc/network"
cat > "$root/etc/network/interfaces"
EOF
	chmod +x "$t/bin/setup-interfaces";;
	*) exit 2;;
esac
chmod +x "$t/bin/network-cli"
for cmd in rc-service rc-update ifup ifdown; do
	printf '#!/bin/sh\ntouch "%s/live"\nexit 1\n' "$t" > "$t/bin/$cmd"
	chmod +x "$t/bin/$cmd"
done
run() {
	rc=0
	printf 'unexpected input\n' | sh "$t/cli" network "$@" > "$t/out" 2>&1 || rc=$?
	[ ! -e "$t/live" ] || fail
}
fail() { cat "$t/out" >&2; exit 1; }
ok() { run "$@"; [ "$rc" = 0 ] || fail; }
ok dhcp eth0 --dry-run
grep -Fxq 'iface eth0 inet dhcp' "$t/out" || fail
[ ! -e "$file" ] || fail
reject() { run "$@"; [ "$rc" = 1 ] || fail; }
export ROOT=$t/wrong LIBDIR=$t/wrong restart=yes WIFIOPTS=/etc/passwd auto=yes
ok dhcp eth0 --yes
printf 'auto lo\niface lo inet loopback\n\nauto eth0\niface eth0 inet dhcp\n' | cmp - "$file"
inode=$(stat -c %i "$file")
ok dhcp eth0 --yes
grep -Fq 'Already configured' "$t/out" || fail
[ "$(stat -c %i "$file")" = "$inode" ] || fail
echo '# custom' >> "$file"
cp "$file" "$t/original"
reject dhcp eth0 --yes
reject dhcp eth0 --dry-run
cmp "$t/original" "$file"
rm "$file"
ln -s "$t/absent" "$file"
reject dhcp eth0 --yes
[ ! -e "$t/absent" ] || fail
rm "$file"
mkdir "$file.d"
touch "$file.d/custom"
reject dhcp eth0 --yes
rm "$file.d/custom"
rmdir "$file.d"
ln -s "$t/absent" "$file.d"
reject dhcp eth0 --yes
rm "$file.d"
mv "$t/etc/network" "$t/other"
ln -s "$t/other" "$t/etc/network"
reject dhcp eth0 --yes
rm "$t/etc/network"
bad() { run "$@"; [ "$rc" = 2 ] || fail; }
bad dhcp eth0
bad dhcp eth0 --dry-run --yes
bad dhcp eth0 --force
for iface in '' lo -foo ../eth0 'eth0 up' 'eth0
up evil' abcdefghijklmnop; do bad dhcp "$iface" --yes; done
reject dhcp absent --yes
for addr in 192.0.2.2 192.0.2.2/0 192.0.2.2/32 192.0.2.02/24 192.0.2.256/24 192.0.2.2/24/24 192.0.2.0/24 192.0.2.255/24 '192.0.2.2/24
up evil'; do
	bad static eth0 "$addr" 192.0.2.1 --yes
done
for gw in 192.0.3.1 192.0.2.2 192.0.2.255 192.0.2.0 '192.0.2.1
up evil'; do
	bad static eth0 192.0.2.2/24 "$gw" --yes
done
ok static eth0 192.0.2.2/24 192.0.2.1 --dry-run
[ ! -e "$t/etc/network" ] || fail
ok static eth0 192.0.2.2/24 192.0.2.1 --yes
printf 'auto lo\niface lo inet loopback\n\nauto eth0\niface eth0 inet static\n\taddress 192.0.2.2/24\n\tgateway 192.0.2.1\n' | cmp - "$file"
ok static eth0 192.0.2.2/24 192.0.2.1 --yes
reject dhcp eth0 --yes
rm "$file"
printf '#!/bin/sh\nexit 0\n' > "$t/bin/setup-interfaces"
chmod +x "$t/bin/setup-interfaces"
reject dhcp eth0 --yes
[ ! -e "$file" ] || fail
cat > "$t/bin/setup-interfaces" <<'EOF'
#!/bin/sh
set -eu
mkdir -p "$3/etc/network"
cat > "$3/etc/network/interfaces"
echo concurrent > "$3/../interfaces"
EOF
reject dhcp eth0 --yes
grep -Fxq concurrent "$file" || fail
echo 'network-cli tests passed'
