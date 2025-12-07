#!/bin/sh

set -e

SCRIPT_DIR=$(realpath $(dirname "$0"))
VERSION=38.2.2
OMIT_PACKAGES="
    nvidia-l4t-jetsonpower-gui-tools
    nvidia-l4t-graphics-demos
    nvidia-l4t-bsp-openrm
    nvidia-l4t-nvpmodel-gui-tools
    nvidia-l4t-bsp-nvgpu
"

if which doas > /dev/null; then
    DOAS=doas
fi

"$DOAS" apk add -t .generatedepends htmlq zstd binutils
trap "\"\$DOAS\" apk del .generatedepends" EXIT

function convdep {
    case "$1" in
        # these are part of alpine-build
        libgcc-s1) ;; # echo so:libgcc_s.so.1;;
        libstdc++6) ;; # echo so:libstdc++.so.6;;

        # these aren't found in alpine's package repository
        libglvnd0) ;; # echo so:libGLdispatch.so.0;;
        libpcre3) ;; # echo so:libpcre.so.3;;

        # these cause dependency conflicts
        libegl1) echo mesa-egl;; # echo so:libEGL.so.1;;
        libgles2) echo mesa-gles;; # echo so:libGLESv2.so.2;;
        libgbm1) echo mesa-gbm;; # echo so:libgbm.so.1;;

        libglib2.0-0t64) ;; # echo so:libglib-2.0.so.0;;

        libx11-6) echo libx11;; # echo so:libX11.so.6;;
        libx11-xcb1) echo libx11;; # echo so:libX11-xcb.so.1;;
        libxext6) echo 	libxext;; # echo so:libXext.so.6;;
        libexpat1) echo libexpat;; # echo so:libexpat.so.1;;
        libcairo2) echo cairo;; # echo so:libcairo.so.2;;
        libwayland-client0) echo wayland-libs-client;; # echo so:libwayland-client.so.0;;
        libwayland-egl1) echo wayland-libs-egl;; # echo so:libwayland-egl.so.1;;
        libxkbcommon0) echo libxkbcommon;; # echo so:libxkbcommon.so.0;;
        libxcb1) echo libxcb;; # echo so:libxcb.so.1;;
        libxcb-dri3-0) echo libxcb;; # echo so:libxcb-dri3.so.0;;
        libxcb-present0) echo libxcb;; # echo so:libxcb-present.so.0;;
        libdatrie1) echo libdatrie-libs;; # echo so:libdatrie.so.1;;
        libfontconfig1) echo fontconfig;; # echo so:libfontconfig.so.1;;
        libharfbuzz0b) echo harfbuzz;; # echo so:libharfbuzz.so.0;;
        libpangoft2-1.0-0) echo pango;; # echo so:libpangoft2-1.0.so.0;;
        libpango-1.0-0) echo pango;; # echo so:libpango-1.0.so.0;;
        libpangocairo-1.0-0) echo pango;; # echo so:libpangocairo-1.0.so.0;;
        libpixman-1-0) echo pixman;; # echo so:libpixman-1.so.0;;
        libxau6) echo libxau;; # echo so:libXau.so.6;;
        libxrender1) echo libxrender;; # echo so:libXrender.so.1;;
        zlib1g) echo zlib;; # echo so:libz.so.1;;
        libasound2t64) echo alsa-lib;; # echo so:libasound.so.2;;
        libgstreamer1.0-0) echo gstreamer;; # echo so:libgstreamer-1.0.so.0;;
        libffi8) echo libffi;; # echo so:libffi.so.8;;
        libwayland-server0) echo wayland-libs-server;; # echo so:libwayland-server.so.0;;
        libaudit1) echo audit-libs;; # echo so:libaudit.so.1;;
        libevdev2) echo libevdev;; # echo so:libevdev.so.2;;
        libseat1) echo libseat;; # echo so:libseat.so.1;;
        liblcms2-2) echo lcms2;; # echo so:liblcms2.so.2;;
        libinput10) echo libinput-libs;; # echo so:libinput.so.10;;
        libjpeg-turbo8) echo libjpeg-turbo;; # echo so:libjpeg.so.8;;
        libpam0g) echo linux-pam;; # echo so:libpam.so.0;;
        libpng16-16t64) echo libpng;; # echo so:libpng16.so.16;;
        libudev1) echo eudev-libs;; # echo so:libudev.so.1;;
        libunwind8) echo libunwind;; # echo so:libunwind.so.8;;
        libwayland-cursor0) echo wayland-libs-cursor;; # echo so:libwayland-cursor.so.0;;

        libc6) echo gcompat;;
        libgtk-3-0t64) echo gtk+3.0;;
        libssl3t64) echo libssl3;;
        libgstreamer-plugins-bad1.0-0) echo gst-plugins-bad;;
        libgstreamer-plugins-base1.0-0) echo gst-plugins-base;;

        # libdrm2) echo libdrm;; # echo so:libdrm.so.2;;
        libdrm2) echo nvidia-l4t-core;;

        gir1.2-appindicator3-0.1) echo AppIndicator3-0.1.typelib;; # ?????

        device-tree-compiler) echo dtc;;
        python3-gi) echo py3-gobject3;;
        python3-tk) echo py3-tkinter;;
        python3-matplotlib) echo py3-matplotlib;;

        # these have the same package name in ubuntu and alpine
       	efibootmgr | \
        xxd | \
        bridge-utils | \
        nvme-cli | \
        mount | \
        python3 | \
        util-linux | \
        rsync) echo "$1";;

        *)
            # check if it's one of the l4t libs
            if [ -d "$SCRIPT_DIR/$1" ] || isomitted "$1"; then
                echo "$1"
            else
                exit 1
            fi
    esac
}

function getcontrol {
    grep "$1:" "$SCRIPT_DIR/$2/src/control/control" | cut -c$(($(echo "$1" | wc -c) + 2))-
}

function getdeps {
    for dep in $(getcontrol Depends "$1" | tr "," "\n" | sed 's/(.*)//' | sed 's/|.*//'); do
        convdep "$dep"
    done | sort | uniq | tr "\n" " " | sed 's/ *$//'
}

function clean {
    find "$SCRIPT_DIR" -type d -name src -maxdepth 2 -exec rm -rf {} \;
}

function list_has {
	local needle="$1"
	local i
	shift
	for i in $@; do
		[ "$needle" = "$i" ] && return 0
		[ "$needle" = "!$i" ] && return 1
	done
	return 1
}

function isomitted {
    list_has "$1" $OMIT_PACKAGES
}

function generate {
    local url="$1"
    local package_commands='	mkdir -p "$(dirname "$pkgdir")"'$'\n''	cp -r "$srcdir/data" "$pkgdir"'

    pkg_name="$(basename "$(dirname "$url")")"
    if isomitted "$pkg_name"; then
        echo "omitting $pkg_name"
        return 0;
    fi

    pkg_dir="$SCRIPT_DIR/$pkg_name"
    src_dir="$pkg_dir/src"

    deb_name="$(basename "$url")"
    deb_path="$pkg_dir/$deb_name"

    mkdir -p "$src_dir/control" "$src_dir/data"

    if [ ! -f "$deb_path" ]; then
        wget -q -O "$deb_path" "$url"
    fi

    ar x --output="$src_dir" "$deb_path"
    tar -C "$src_dir/control" -xf "$src_dir/control.tar"
    cat "$src_dir/data.tar.zst" | unzstd | tar -C "$src_dir/data" -p -x || true

    # rm "$src_dir/control.tar" "$src_dir/data.tar.zst" "$src_dir/debian-binary"

    rm -f "$pkg_dir/APKBUILD"

    if [ -f "$pkg_dir/APKBUILD.vars" ]; then
        . "$pkg_dir/APKBUILD.vars"
    fi

    # some hooks have checks that prevent installation if it deems unfit, so it's omitted to force installation
    # preinst:pre-install
    # postinst:post-install
    # postrm:post-deinstall
    for pair in prerm:pre-deinstall; do
        deb_file="${pair%:*}"
        alpine_file="$pkg_name.${pair#*:}"

        if [ -f "$pkg_dir/$alpine_file" ] && [ -z "$(diff "$src_dir/control/$deb_file" "$pkg_dir/$alpine_file")" ]; then
            rm "$pkg_dir/$alpine_file"
        fi

        if [ -f "$src_dir/control/$deb_file" ] && [ ! -f "$pkg_dir/$alpine_file" ]; then
            package_commands="$package_commands"$'\n'"	cp \$srcdir/control/$deb_file $alpine_file"
            package_commands="$package_commands"$'\n'"	install=\"\$install $alpine_file\""
            extra_cleanup_files="$extra_cleanup_files $alpine_file"
        fi
    done

    if [ -d "$src_dir/data/usr/lib/modules" ]; then
        # this is prepended in reversed order
        package_commands='	rmdir "$srcdir/data/usr" || true'$'\n'"$package_commands"
        package_commands='	rmdir "$srcdir/data/usr/lib" || true'$'\n'"$package_commands"
        package_commands='	mv "$srcdir/data/usr/lib/modules" "$pkgdir/lib"'$'\n'"$package_commands"
        package_commands='	mkdir -p "$pkgdir/lib"'$'\n'"$package_commands"
    fi

    src_files="$(ls -1 "$pkg_dir" | sed -e '/^pkg$/d' -e '/^src$/d' -e '/^APKBUILD/d')"

    if [ -n "$extra_cleanup_files" ]; then
        extra_cleanup_commands="$extra_cleanup_commands"$'\n'"	rm -f$extra_cleanup_files"
    fi

    extra_vars="$extra_vars"$'\n'"depends=\"${depends:-"$(getdeps "$pkg_name") $depends_append"}\""
    extra_vars="$extra_vars"$'\n'"makedepends=\"${makedepends:-"zstd $makedepends_append"}\""
    extra_vars="$extra_vars"$'\n'"options=\"${options:-"!check ldpath-recursive $options_append"}\""

    if [ -n "$extra_cleanup_commands" ]; then
        cleanup_function=$'\n\ncleanup_srcdir() {\n	default_cleanup_srcdir'$extra_cleanup_commands$'\n}'
    fi

    for v in somask provides replaces; do
        if [ -n "$(eval echo \$$v)" ]; then
            extra_vars="$extra_vars"$'\n'"$v=\"$(eval echo \$$v)\""
        fi
    done

    cat > "$pkg_dir/APKBUILD" << EOF
pkgname=$pkg_name
pkgver=$VERSION
pkgrel=0
pkgdesc="$(getcontrol Description "$pkg_name")"
url="$(getcontrol Homepage "$pkg_name")"
arch="aarch64"
license="Proprietary"$extra_vars
source="
$url
$(echo "$src_files" | sed '/\.deb$/d')
"

unpack() {
	local u
	if [ -z "\$force" ]; then
		verify || return 1
		initdcheck || return 1
	fi

	mkdir -p "\$srcdir/control" "\$srcdir/data"

	ar x --output="\$srcdir" "\$SRCDEST/\$(filename_from_uri \$source)"
	tar -C "\$srcdir/control" -xf "\$srcdir/control.tar"
	cat "\$srcdir/data.tar.zst" | unzstd | tar -C "\$srcdir/data" -x

	rm "\$srcdir/control.tar" "\$srcdir/data.tar.zst" "\$srcdir/debian-binary"

	if [ -z "\$force" ]; then
		cd "\$srcdir/data"
		md5sum -c "\$srcdir/control/md5sums" || return 1
		cd -
	fi
}

package() {
$package_commands
}$cleanup_function

sha512sums="
$(cd $pkg_dir && echo "$src_files" | xargs sha512sum)
"
EOF

    echo "$pkg_name"
}

deb_urls=$(
    wget -q -O- https://repo.download.nvidia.com/jetson/ \
        | htmlq 'a[href*="jetson/som"]' -a href \
        | grep "$VERSION" \
        | grep l4t
)

filtered_urls=$(
    if [ "${#}" -gt 0 ]; then
        for pkg in "${@}"; do
            url=$(echo "$deb_urls" | grep "/$pkg/")
            if [ -n "$url" ]; then
                echo "$url"
            fi
        done
    else
        echo "$deb_urls"
    fi
)

PROGRESS_FIFO="$(mktemp -u)"
mkfifo "$PROGRESS_FIFO"
trap "rm $PROGRESS_FIFO" EXIT

echo "$filtered_urls" | while read -r url; do generate "$url" > "$PROGRESS_FIFO" & done

total=$(echo "$filtered_urls" | wc -l)
echo "generating $total packages"

count=0
while read -r line; do
    count=$(($count + 1))
    printf "(%0${#total}d/%d) %s\n" "$count" "$total" "$line"
done < "$PROGRESS_FIFO"
