#!/usr/bin/env bash
# U00 only: verify inputs and inspect SDK. No build or target execution.
set -euo pipefail
export LC_ALL=C
umask 022
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if [[ $# -ne 1 ]]; then
    echo "Usage: bash scripts/verify-u00.sh EVIDENCE_DIR" >&2
    exit 2
fi
mkdir -p -- "$1"
evidence=$(cd -- "$1" && pwd)
if [[ -n $(ls -A -- "$evidence") ]]; then
    echo "Evidence directory must be empty: $evidence" >&2
    exit 2
fi
work=$(mktemp -d)
trap 'rc=$?; printf "exit_code=%s\n" "$rc" > "$evidence/status.txt"; rm -rf -- "$work"; exit "$rc"' EXIT
cp "$project/inputs/u00.lock" "$evidence/"
cd -- "$work"
mkdir downloads sdk
: > "$evidence/sha256sums.observed"
: > "$evidence/sha512sums.observed"
: > "$evidence/git-blobs.observed"
while IFS='|' read -r name url sha256 sha512 blob; do
    [[ -z $name || $name == \#* ]] && continue
    [[ $name =~ ^[A-Za-z0-9._-]+$ && $name != . && $name != .. ]]
    [[ $sha256 == - || $sha256 =~ ^[a-f0-9]{64}$ ]]
    [[ $sha512 == - || $sha512 =~ ^[a-f0-9]{128}$ ]]
    [[ $blob == - || $blob =~ ^[a-f0-9]{40}$ ]]
    [[ $sha256 != - || $sha512 != - || $blob != - ]]
    printf '\n===== %s =====\n' "$name"
    curl --fail --location --proto '=https' --proto-redir '=https' \
        --retry 3 --connect-timeout 20 --max-time 600 \
        --output "downloads/$name" "$url"
    (
        cd downloads
        sha256sum "$name" | tee -a "$evidence/sha256sums.observed"
        sha512sum "$name" | tee -a "$evidence/sha512sums.observed"
        if [[ $sha256 != - ]]; then
            printf '%s  %s\n' "$sha256" "$name" | sha256sum --check --strict
        fi
        if [[ $sha512 != - ]]; then
            printf '%s  %s\n' "$sha512" "$name" | sha512sum --check --strict
        fi
        if [[ $blob != - ]]; then
            actual=$(git hash-object --no-filters "$name")
            printf '%s  %s\n' "$actual" "$name" | tee -a "$evidence/git-blobs.observed"
            [[ $actual == "$blob" ]]
        fi
    )
    case "$name" in
        APKBUILD|*.patch|drbd.initd|*.buildinfo)
            cp "downloads/$name" "$evidence/" ;;
    esac
    printf 'Verified: %s\n' "$name"
done < "$project/inputs/u00.lock"

# Validate archive readability and capture license paths, without running source.
tar -tzf downloads/drbd-utils-9.22.0.tar.gz > "$evidence/source-files.txt"
grep -Ei '/(COPYING[^/]*|LICENSE[^/]*|Copyright[^/]*)$' \
    "$evidence/source-files.txt" > "$evidence/license-paths.txt"

# SDK is the official published binary archive, not the custom firmware toolchain.
tar --zstd -xf "downloads/openwrt-sdk-25.12.0-kirkwood-generic_gcc-14.3.0_musl_eabi.Linux-x86_64.tar.zst" -C sdk
gcc=$(find sdk -path '*/staging_dir/toolchain-*/bin/*' -name 'arm-openwrt-linux-muslgnueabi-gcc' -print -quit)
[[ -n $gcc && -x $gcc ]]
gcc=$(realpath "$gcc")
{
    printf 'Compiler: %s\n' "$gcc"
    file "$gcc"
    "$gcc" --version
    machine=$("$gcc" -dumpmachine)
    version=$("$gcc" -dumpfullversion)
    printf 'Target: %s\nGCC: %s\n' "$machine" "$version"
    [[ $machine == arm-openwrt-linux-muslgnueabi ]]
    [[ $version == 14.3.0 ]]
    "$gcc" -print-sysroot
    "$gcc" -v
} 2>&1 | tee "$evidence/toolchain.txt"
find sdk -type d -name 'target-arm_xscale_musl_eabi*' -print > "$evidence/target-dirs.txt"
# A successful U00 run supplies observed hashes for review; never rewrites the lock.
printf '\nU00 input verification completed; review evidence and freeze source SHA256.\n'
