#!/bin/sh

set -ex

SCRIPT_DIR=$(dirname $(realpath $0))
KEY_DIR=$SCRIPT_DIR/.abuild
KEY_FILE=$(basename "$(find "$KEY_DIR" -name '*.rsa' | head -n1)")
CONTAINER=apkbuild
ALPINE_VERSION=3.22
REPO=jetson/jetpack-7.0
PACKAGES="$@"
DOCKER=container

mkdir -p "$SCRIPT_DIR/packages/v${ALPINE_VERSION}"
# -v "$KEY_DIR/$KEY_FILE.pub:/etc/apk/keys/$KEY_FILE.pub" \
"$DOCKER" run --name "$CONTAINER" \
    -v "$KEY_DIR:/root/.abuild" \
    -v "$SCRIPT_DIR:$SCRIPT_DIR" \
    -v "$SCRIPT_DIR/packages:/root/packages" \
    -w "$SCRIPT_DIR" \
    -dt "alpine:$ALPINE_VERSION"
trap '"$DOCKER" rm -f "$CONTAINER"' EXIT

"$DOCKER" exec "$CONTAINER" apk add alpine-sdk
"$DOCKER" exec "$CONTAINER" cp /root/.abuild/$KEY_FILE.pub /etc/apk/keys/

if [ "$REPO" != "$(basename "$REPO")" ]; then
    REPOSUBDIR="/$(dirname "$REPO")"
fi

for package in $PACKAGES; do
    "$DOCKER" exec \
        -e PACKAGER_PRIVKEY="/root/.abuild/$KEY_FILE" \
        -w "$SCRIPT_DIR/$REPO/$package" "$CONTAINER" \
        abuild -P "/root/packages/v${ALPINE_VERSION}${REPOSUBDIR}" -F -r
done
