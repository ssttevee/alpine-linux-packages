#!/bin/sh

set -e

SCRIPT_DIR=$(dirname $(realpath $0))
KEY_DIR=$SCRIPT_DIR/.abuild
KEY_FILE=$(basename "$(find "$KEY_DIR" -name '*.rsa' | head -n1)")
CONTAINER=apkbuild
ALPINE_VERSION=3.22
REPO=jetson/jetpack-7.0
PACKAGES="$@"
DOCKER=container

mkdir -p "$SCRIPT_DIR/packages/v${ALPINE_VERSION}"

if ! container i inspect alpine:$ALPINE_VERSION-abuild > /dev/null 2>&1; then
    ctxdir="$(mktemp -d)"
    trap 'rm -rf "$ctxdir"' EXIT
    cat > "$ctxdir/Dockerfile" <<EOF
FROM alpine:$ALPINE_VERSION
RUN apk add alpine-sdk lua-aports doas
RUN adduser -D builder && \
    addgroup builder abuild && \
    echo "permit nopass :abuild" > /etc/doas.d/doas.conf
USER builder
EOF
    "$DOCKER" build -f "$ctxdir/Dockerfile" "$ctxdir" -t alpine:$ALPINE_VERSION-abuild
    trap - EXIT
fi

"$DOCKER" run --name "$CONTAINER" \
    -v "$KEY_DIR:/home/builder/.abuild" \
    -v "$SCRIPT_DIR:$SCRIPT_DIR" \
    -v "$SCRIPT_DIR/packages:/home/builder/packages" \
    -w "$SCRIPT_DIR" \
    -dt "alpine:$ALPINE_VERSION-abuild"
trap '"$DOCKER" rm -f "$CONTAINER"' EXIT

"$DOCKER" exec "$CONTAINER" doas cp /home/builder/.abuild/$KEY_FILE.pub /etc/apk/keys/

if [ "$REPO" != "$(basename "$REPO")" ]; then
    REPOSUBDIR="/$(dirname "$REPO")"
fi

if [ -n "$PACKAGES" ]; then
    for package in $PACKAGES; do
        "$DOCKER" exec \
            -e PACKAGER_PRIVKEY="/home/builder/.abuild/$KEY_FILE" \
            -e REPODEST="/home/builder/packages/v$ALPINE_VERSION$REPOSUBDIR" \
            -w "$SCRIPT_DIR/$REPO/$package" "$CONTAINER" \
            abuild -f -F -r
    done
else
    "$DOCKER" exec \
        -e PACKAGER_PRIVKEY="/home/builder/.abuild/$KEY_FILE" \
        -w "$SCRIPT_DIR/$REPO/$package" "$CONTAINER" \
        buildrepo \
            -a "$SCRIPT_DIR$REPOSUBDIR" \
            -d "/home/builder/packages/v$ALPINE_VERSION$REPOSUBDIR" \
            "$(basename "$REPO")"
fi
