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

`rockpi4.config` accepts built-ins (`=y`) and modules (`=m`), not disables. It extends the image project's original 29 built-ins with the ES8316 and audio graph drivers as modules. The test pins the baseline digest separately from the audio additions. The boot profile must still include and load `pl330` early for I²S DMA. Keep experimental APKs in separate local repositories: the control and candidate share upstream version metadata and are not interchangeable. Bump the release before publishing any replacement.

## Offline x86_64 → ARM64 development build

After generation above, run from this directory with Bash and Docker. Use a fresh volume for every build; the source cache must contain both matching upstream archives. The build runs as UID 10000 with no network, using native Clang/LLVM, not QEMU. `-d` skips automatic dependency installation; the image supplies host build tools. This packages the ARM64 runtime and docs only. The upstream `-dev` package contains host executables and must not be distributed as ARM64 from this build. Use a native ARM64 builder for that package.

```bash
set -eo pipefail
image=local/rocklab-kernel:3.24
docker build -t "$image" - < Containerfile
volume=$(docker volume create)
echo "Build volume: $volume"
mkdir "$work/rockpi4" "$work/distfiles"
cp -r "$work/linux-rockpi4" "$work/rockpi4/"
cp "$aports/../distfiles/"{linux-6.18.tar.xz,patch-6.18.44.patch.xz} "$work/distfiles/"
tar -C "$work" -cf - rockpi4 distfiles | docker run --rm -i --network none -v "$volume:/work" "$image" tar xf -
epoch=$(git -c safe.directory="$aports" -C "$aports" show -s --format=%ct "$rev")
docker run --rm -i --network none --cpus=10 --memory=24g -v "$volume:/work" \
  --tmpfs /etc/apk/keys:uid=10000,gid=10000,mode=0755 -e SOURCE_DATE_EPOCH="$epoch" \
  "$image" sh -s < cross-build.sh
mkdir "$work/result"
docker run --rm --network none -v "$volume:/work:ro" "$image" tar -C /work/output -cf - keys rockpi4 | tar -C "$work/result" -xf -
```

Keep the public key and repository together. The disposable APK private key disappears with the container. Do not publish these development packages. Remove only your own build volume after exporting and testing; it contains the compiler cache, kernel module signing material and build tree. For debugging a completed compilation with no output directory yet, use `sh -s -- package-only` instead; never reuse a stale tree after changing inputs.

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
