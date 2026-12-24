# linux-rockpi4 (aarch64)

Use the [package builder](../README.md) for a complete build or the no-kernel integration test. To test the reviewed aports release tags independently, run here with Git, Python 3.9+, sh and sha512sum:

```sh
set -e
work=$(mktemp -d)
git init -q "$work/aports"
git -C "$work/aports" remote add origin https://github.com/alpinelinux/aports.git
for tag in v3.25.1 v3.24.4; do
    case $tag in
        v3.25.1) rev=23591324c1a3658d08c79dbf8ddda4dec89627a4 ;;
        v3.24.4) rev=105b835acd9971b9770fb61f5a1ddcc133c180dc ;;
    esac
    git -C "$work/aports" fetch --depth=1 --filter=blob:none origin "refs/tags/$tag:refs/tags/$tag"
    test "$(git -C "$work/aports" rev-parse "refs/tags/$tag^{commit}")" = "$rev"
    python3 generate.py "$work/aports" "$rev" "$work/$tag/linux-rockpi4"
done
sh test.sh "$work/v3.25.1/linux-rockpi4" 7.3.9-r0
sh test.sh "$work/v3.24.4/linux-rockpi4" 6.18.60-r0
```

The generator reads `main/linux-lts` via `git archive`, not the checkout. Only the generated directory is an aport. It sets `FLAVOR=rockpi4` before Alpine selects packages, restricts `arch` to aarch64 and appends the new checksum last to match source order. Alpine's version, release, patches, firmware dependencies and packaging functions remain in place. No provider override or replacement of `linux-lts` is needed. Only test trusted commits: the test sources the generated APKBUILD.

`rockpi4.config` supplies 18 explicit selections (`=y` or `=m`, not disables). `rockpi4.required` is assertion-only: it covers those selections and 13 settings inherited from Alpine or selected by Kconfig. After signature verification, `cross-build.sh` checks all 31 values in the runtime APK's `boot/config-$release` before export. To check an extracted config, run `python3 check_config.py PATH`.

`test.sh` defaults to `7.3.9-r0` from `v3.25.1`. Only Alpine 3.24.4 offers the separate [pinned current recipe](../current.lock.json) (`7.3.10-r0`). Neither track follows a moving package index.

The test pins the generated input baseline per version and checks the ES8316 and audio graph additions separately. For a new pin, review the input diff and add its baseline; compare `olddefconfig` output before and after any fragment reduction on that same kernel and toolchain. If a required value stops being selected, restore the necessary input rather than weakening the check. Config checks cannot establish playback. Load `pl330` early for I²S DMA.

`cross-build.sh` runs inside the disposable x86_64 LLVM builder. The container provides build dependencies; `abuild -d` skips dependency installation, not source verification. Only the runtime APK is exported. The `-dev` package would contain host tools and requires a native ARM64 build. Do not reuse build trees after changing inputs or mix builds with identical package versions.
