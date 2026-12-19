#!/bin/sh
# Usage: ./test.sh [new-output-directory]
set -eu
case ${ALPINE_VERSION-3.25.1} in
	3.25.1) branch=3.25 ;;
	3.24.4) branch=3.24 ;;
	*) echo 'Unsupported ALPINE_VERSION' >&2; exit 2 ;;
esac
out=${1-}
[ "$#" -le 1 ] || exit 2
if [ -n "$out" ]; then
	mkdir -- "$out"
	out=$(cd "$out" && pwd)
fi
cd "$(dirname "$0")"
container=$(docker run --rm -d "alpine:$branch" sleep 1200)
trap 'docker rm -f "$container" >/dev/null' EXIT
trap 'exit 1' INT TERM HUP
for f in APKBUILD ROCKPi4.conf HiFi.conf mock-card.c check.sh; do
	docker cp "$f" "$container:/$f"
done
docker exec -i "$container" sh -eu <<'BUILD'
apk add -q --no-cache abuild gcc musl-dev linux-headers alsa-utils
pkg=rockpi4b-plus-ucm
adduser -D builder
addgroup builder abuild
port=/home/builder/rockpi4/$pkg
mkdir -p "$port"
cp /APKBUILD /ROCKPi4.conf /HiFi.conf "$port/"
chown -R builder /home/builder/rockpi4
export ABUILD_USERDIR=/home/builder/.abuild REPODEST=/home/builder/packages
su builder -c 'abuild-keygen -anq'
cp /home/builder/.abuild/*.pub /etc/apk/keys/
cd "$port"
su builder -c 'abuild -d'
repo=/home/builder/packages/rockpi4/$(apk --print-arch)
set -- "$repo"/*.apk
[ "$#" = 1 ]
apk verify "$1"
tar -xzOf "$1" .PKGINFO | grep -Fx 'arch = noarch'
tar -tzf "$1" | grep -vE '^\.(SIGN\.|PKGINFO$)|/$' | sort > /payload
diff -u - /payload <<'FILES'
usr/share/alsa/ucm2/Rockchip/ROCKPi4/HiFi.conf
usr/share/alsa/ucm2/Rockchip/ROCKPi4/ROCKPi4.conf
usr/share/alsa/ucm2/conf.d/Analog/radxa-RadxaROCKPi4A.conf
usr/share/alsa/ucm2/conf.d/Analog/radxa-RadxaROCKPi4B.conf
FILES
mkdir -p /guest/etc/apk/keys /export/aarch64 /export/keys
cp /home/builder/.abuild/*.pub /export/keys/
cp -L /usr/share/apk/keys/aarch64/* /export/keys/* /guest/etc/apk/keys/
cp /etc/apk/repositories /guest/etc/apk/
apk --root /guest --arch aarch64 --initdb --no-cache --no-scripts add "$1"
apk --root /guest info -e alsa-ucm-conf
# Exercise the actual aarch64 installation with native alsa-lib.
export ALSA_CONFIG_UCM2=/guest/usr/share/alsa/ucm2
mkdir /dev/snd
touch /dev/snd/controlC2
gcc -Wall -Werror -shared -fPIC -o /mock.so /mock-card.c
sh /check.sh
cp "$1" /export/aarch64/
cd /export
sha256sum aarch64/* keys/*
BUILD
if [ -n "$out" ]; then
	docker cp "$container:/export/." "$out/"
fi
