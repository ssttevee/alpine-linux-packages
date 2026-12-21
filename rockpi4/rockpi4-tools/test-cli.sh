#!/bin/sh
set -eu
x=$(mktemp -d); trap 'rm -rf "$x"' EXIT
sed "s|^helpers=/usr/libexec/rockpi4$|helpers=$x|" rockpi-config > "$x/config"
grep -Fxq "helpers=$x" "$x/config"
sed "s|^helpers=/usr/libexec/rockpi4$|helpers=$x|" cli > "$x/cli"
chmod +x "$x/cli"
cat > "$x/mock" <<'EOF'
#!/bin/sh
if read -r anything; then exit 88; fi
[ "$(umask)" = 0022 ] || exit 89
echo "${0##*/} $*" >> "$log"
printf 'a"b\\c\t\nend\n'
exit "${rc:-0}"
EOF
chmod +x "$x/mock"
umask 022
for f in rockpi-info rockpi-pinout board-cli system-cli network-cli alpine-cli audio check-mounts installer dialog; do ln -s mock "$x/$f"; done
export log=$x/log PATH=$x:$PATH
call() { printf 'do not consume\n' | sh "$x/config" "$@"; }
check() {
    want=$1; shift; : > "$log"; call "$@" > "$x/out"
    [ "$(cat "$log")" = "$want" ] || exit 1
}
check 'rockpi-info ' info
check 'rockpi-info ' status
check 'rockpi-pinout ' pinout
check 'board-cli interfaces enable i2c7 --dry-run' interfaces enable i2c7 --dry-run
check 'board-cli persistence enable srv --yes' persistence enable srv --yes
check 'board-cli storage adopt --confirm ADOPT-0123456789abcdef' storage adopt --confirm ADOPT-0123456789abcdef
check 'system-cli hostname set test --yes' hostname set test --yes
check 'alpine-cli lbu status' lbu status
check 'alpine-cli apk-cache setup --dry-run' apk-cache setup --dry-run
check 'installer check digest' storage install check digest
check 'audio silence' audio test --silent
check 'audio status' --json audio status
expected='{"ok":true,"exit_code":0,"output":"a\"b\\c\t\nend\n"}'
[ "$(cat "$x/out")" = "$expected" ] || { cat "$x/out"; exit 1; }
check 'network-cli dhcp eth0 --dry-run' network dhcp eth0 --dry-run
check 'network-cli static eth0 192.0.2.2/24 192.0.2.1 --yes' network static eth0 192.0.2.2/24 192.0.2.1 --yes
check 'system-cli network disable --dry-run' network disable --dry-run
: > "$log"; rc=17; export rc; code=0; call --json --check > "$x/out" || code=$?; unset rc
[ "$code" = 17 ]; grep -Fq '"ok":false,"exit_code":17' "$x/out"
for args in 'interfaces set --json --yes' 'storage install write --json CID --backup-confirmed' 'info --json' '--json' '--yes' 'info --yes' 'pinout foo' 'audio test' 'audio silence' 'audio status more' 'storage install' 'unknown' '--json info --json'; do
    : > "$log"; code=0; call $args > "$x/out" 2>&1 || code=$?; [ "$code" = 2 ]; [ ! -s "$log" ]
done
echo 'CLI dispatch and JSON passed'
