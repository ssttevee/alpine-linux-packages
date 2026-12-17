# linux-rockpi4 (aarch64)

Run here with Git, Python 3.9+, sh and sha512sum. Use a trusted local aports clone; the test sources the generated APKBUILD.

```sh
set -e
aports=/opt/data/projects/radxa-rock-pi-4b-plus-alpine-linux/.cache/aports
rev=73d5493e10884b94fa2fe468f33f9b8427193273
work=$(mktemp -d)
python3 generate.py "$aports" "$rev" "$work/linux-rockpi4"
sh test.sh "$work/linux-rockpi4"
```

The generator reads `main/linux-lts` via `git archive`, not the checkout. Use a new output directory outside aports each time. Only the generated directory is an aport. It sets `FLAVOR=rockpi4` before Alpine selects packages, restricts `arch` to aarch64 and appends the new checksum last to match source order. Alpine's version, release, patches, firmware dependencies and packaging functions remain in place. No provider override or replacement of `linux-lts` is needed.

`rockpi4.config` promotes drivers needed before the diskless modloop is available. The fragment accepts built-ins (`CONFIG_NAME=y`) only. Existing settings are replaced in place and missing settings and comments appended in fragment order. At the pinned revision this reproduces the image project's `0001-linux-lts-build-in-RK3399-board-drivers.patch` config byte for byte, without audio changes. The test pins that digest and package metadata; review both before updating the baseline.

## Optional Alpine smoke test (no kernel build)

From the same shell, with Docker and the two cached distfiles, send only the selected inputs to a disposable Alpine container. This checks real abuild source verification and patching, then resolves the config with LLVM for arm64. It does not require a signing key or ARM emulation.

```sh
tar -cf - test.sh generate.py rockpi4.config -C "$work" linux-rockpi4 \
  -C "$aports/../distfiles" linux-6.18.tar.xz patch-6.18.44.patch.xz |
docker run --rm -i alpine:3.24 sh -ec '
  mkdir /work /out
  cd /work
  tar xf -
  apk add --no-cache python3 abuild flex bison gcc musl-dev make xz clang lld llvm
  sh test.sh linux-rockpi4
  cd linux-rockpi4
  CHOST=aarch64-alpine-linux-musl abuild -F -s /work listpkg validate unpack prepare
  cp rockpi4.aarch64.config /out/.config
  make -C src/linux-6.18 ARCH=arm64 LLVM=1 O=/out olddefconfig
  grep ^CONFIG_ ../rockpi4.config | while read -r setting; do
    grep -Fxq "$setting" /out/.config || { echo "Missing: $setting"; exit 1; }
  done
'
```
