#!/bin/sh
# Build in a clean disposable container. Never expose a device or a host signing key.
set -eu
cd "$(dirname "$0")"
case ${ALPINE_VERSION:-3.25.1} in
    3.25.1) branch=3.25;; 3.24.4) branch=3.24;; *) exit 2;;
esac
[ "$#" -le 1 ] || exit 2
scripts='rockpi-config rockpi-info media configure-mounts create-partition check-mounts rockpi-pinout interfaces audio adopt-plan detach-plan installer system-menu cli alpine-cli board-cli system-cli network-cli'
tar cf - $scripts test-*.sh |
    docker run --rm -i --network none --read-only --cap-drop ALL --tmpfs /tmp:exec --user 65534:65534 "alpine:$branch" sh -ec '
        cd /tmp; tar xf -
        for t in test-*.sh; do sh "$t"; done'
c=$(docker run -d --rm "alpine:$branch" sleep 900)
trap 'docker rm -f "$c" >/dev/null' EXIT
trap 'exit 1' INT TERM HUP
tar cf - APKBUILD $scripts | docker exec -i "$c" sh -ec 'mkdir /src; cd /src; tar xf -'
docker exec -i "$c" sh -eu <<'BUILD'
apk add -q --no-cache abuild dtc
adduser -D -G abuild builder
export ABUILD_USERDIR=/home/builder/.abuild REPODEST=/home/builder/packages
port=/home/builder/rockpi4/rockpi4-tools
mkdir -p "$port"; cp /src/* "$port"; chown -R builder /home/builder/rockpi4
su builder -c 'abuild-keygen -anq'
cp "$ABUILD_USERDIR"/*.rsa.pub /etc/apk/keys/
cd "$port"; su builder -c 'abuild -d'
set -- "$REPODEST"/rockpi4/*/rockpi4-tools-*.apk
[ "$#" = 1 ]; apk verify "$1"; apk verify "${1%/*}/APKINDEX.tar.gz"
tar tzf "$1" > /tmp/contents
if grep -E '^\.(pre-|post-|trigger)|update-kernel|^[^.].*\.rsa' /tmp/contents; then exit 1; fi
mkdir -p /export/aarch64 /export/keys /guest/etc/apk/keys
cp "$1" /export/aarch64/; cp "$ABUILD_USERDIR"/*.rsa.pub /export/keys/
cp -L /usr/share/apk/keys/aarch64/* /export/keys/* /guest/etc/apk/keys/
apk --arch aarch64 --root /guest --initdb --no-scripts --repositories-file /etc/apk/repositories --no-cache add "$1"
for p in abuild gcc mkinitfs squashfs-tools fakeroot; do
    if apk --root /guest info -e "$p"; then exit 1; fi
done
apk add -q --no-cache "$1"
for name in i2c2 i2c7 pwm0 pwm1 spi2; do
    overlay=/usr/share/rockpi4/overlays/$name.dtbo
    cmp "$overlay" "/guest$overlay"
    fdtget -l "$overlay" / | grep -Fx fragment@0
done
writer=/usr/libexec/rockpi4/install-emmc.sh
test -x "$writer"; cmp "$writer" "/guest$writer"; sh -n "$writer"
echo "c294010075cfb080b59050493206f4768e7c8d88df19bf074fe3d0c431b003d4  $writer" | sha256sum -c -
for f in rockpi-config rockpi-info media configure-mounts create-partition check-mounts rockpi-pinout interfaces audio adopt-plan detach-plan installer system-menu cli alpine-cli board-cli system-cli network-cli; do
    case $f in rockpi-config|rockpi-info|rockpi-pinout) dest=$(command -v "$f");; *) dest=/usr/libexec/rockpi4/$f;; esac
    test -x "$dest"; cmp "$dest" "/src/$f"; cmp "$dest" "/guest$dest"; sh -n "$dest"
done
rockpi-config --help
rockpi-config --json pinout > /tmp/pins.json
grep -Fq '{"ok":true,"exit_code":0,' /tmp/pins.json
if rockpi-config --json storage install check invalid </dev/null; then exit 1; fi
if rockpi-config --json persistence verify </dev/null; then exit 1; fi
if rockpi-config --check; then exit 1; fi
if /usr/libexec/rockpi4/media boot; then exit 1; fi
if /usr/libexec/rockpi4/create-partition plan; then exit 1; fi
BUILD
if [ "$#" = 1 ]; then mkdir "$1"; docker cp "$c:/export/." "$1"; fi
