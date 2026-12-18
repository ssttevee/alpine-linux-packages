# linux-rockpi4 (aarch64)

Use the [package builder](../README.md) for a complete build or the no-kernel integration test. To compare the current recipe and the original control independently, run here with Git, Python 3.9+, sh and sha512sum:

```sh
set -e
work=$(mktemp -d)
git init -q "$work/aports"
git -C "$work/aports" remote add origin https://github.com/alpinelinux/aports.git
for rev in 7a743fa4d6c109024cf7238a82de6cdea06783ac 73d5493e10884b94fa2fe468f33f9b8427193273; do
    git -C "$work/aports" fetch --depth=1 --filter=blob:none origin "$rev"
    python3 generate.py "$work/aports" "$rev" "$work/$rev/linux-rockpi4"
done
sh test.sh "$work/7a743fa4d6c109024cf7238a82de6cdea06783ac/linux-rockpi4" 6.18.68-r0
sh test.sh "$work/73d5493e10884b94fa2fe468f33f9b8427193273/linux-rockpi4"
```

The generator reads `main/linux-lts` via `git archive`, not the checkout. Only the generated directory is an aport. It sets `FLAVOR=rockpi4` before Alpine selects packages, restricts `arch` to aarch64 and appends the new checksum last to match source order. Alpine's version, release, patches, firmware dependencies and packaging functions remain in place. No provider override or replacement of `linux-lts` is needed. Only test trusted commits: the test sources the generated APKBUILD.

`rockpi4.config` accepts built-ins (`=y`) and modules (`=m`), not disables. The test pins a separate baseline digest per version and checks the ES8316 and audio graph additions separately. The default remains the 6.18.44-r0 control. These are input checks, not proof of the effective kernel configuration or playback. Load `pl330` early for I²S DMA.

`cross-build.sh` runs inside the disposable x86_64 LLVM builder. The container provides build dependencies; `abuild -d` skips dependency installation, not source verification. Only the runtime APK is exported. The `-dev` package would contain host tools and requires a native ARM64 build. Do not reuse build trees after changing inputs or mix builds with identical package versions.
