# Optional ARM64 kernel compiler cache

Without `ROCKPI4_CCACHE_VOLUME`, compilation uses plain Clang. The CLI and `--check` are unchanged. On a **private, trusted Docker daemon**, create a fresh local volume once and keep its printed ID for repeat builds:

```bash
cache=$(docker volume create --label rockpi4.ccache=trusted-v1)
printf '%s\n' "$cache"
ROCKPI4_CCACHE_VOLUME="$cache" bash rockpi4/build.sh "$PWD/board-input"
ROCKPI4_CCACHE_VOLUME="$cache" bash rockpi4/build.sh "$PWD/board-input-next"
# When no builds are using it:
docker volume rm "$cache"
```

Treat cached objects like executable inputs. Never import a cache, use one writable by other users or untrusted jobs, or expose this volume to pull requests. The required label prevents accidental reuse, not malicious writes. Use separate volumes per trust boundary; discard a suspect cache and rebuild without it. Paths, driver options and unlabeled volumes are rejected. Docker volume pruning may delete an idle cache.

Only offline compilation mounts `/ccache` (15 GB target, cumulative stats on stderr). The builder image ID and kernel track separate entries; compiler checks use content. No remote storage or relaxed checks. Each build gets fresh `/work` for sources, temporary files, module signing material, build tree and packages. APK key generation, packaging and export use a separate container without the cache. The kernel build hostname is `rockpi4-builder` even without caching. This does not make generated keys, signed APKs or rolling toolchain images reproducible.

Run `bash rockpi4/test-cache.sh` to build the toolchain image and compile a tiny AArch64 object through abuild in fresh containers. It compares object hashes, checks the hostname and cache counters, and removes its own volumes. It does not build Linux or sign packages.
