#!/bin/sh

set -ex

SCRIPT_DIR=$(dirname $(realpath $0))
KEY_DIR=$SCRIPT_DIR/.abuild
KEY_FILE=$(basename "$(find "$KEY_DIR" -name '*.rsa' | head -n1)")
CONTAINER=apkbuild
ALPINE_VERSION=3.22
REPO=custom
PACKAGES="$@"

mkdir -p "$SCRIPT_DIR/packages/v${ALPINE_VERSION}"
docker run --name "$CONTAINER" \
    -v "$KEY_DIR:/root/.abuild" \
    -v "$KEY_DIR/$KEY_FILE.pub:/etc/apk/keys/$KEY_FILE.pub" \
    -v "$SCRIPT_DIR:$SCRIPT_DIR" \
    -v "$SCRIPT_DIR/packages:/root/packages" \
    -w "$SCRIPT_DIR" \
    -dt "alpine:$ALPINE_VERSION"
trap 'docker rm -f "$CONTAINER"' EXIT

docker exec "$CONTAINER" apk add alpine-sdk

for package in $PACKAGES; do
    docker exec \
        -e PACKAGER_PRIVKEY="/root/.abuild/$KEY_FILE" \
        -w "$SCRIPT_DIR/$REPO/$package" "$CONTAINER" \
        abuild -P "/root/packages/v${ALPINE_VERSION}" -F -r
done
