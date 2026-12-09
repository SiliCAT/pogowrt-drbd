#!/usr/bin/env bash
# U02.01-03: controlled single/double upstream patch probes; never install.
set -euo pipefail
export LC_ALL=C TZ=UTC
umask 022
project=$(cd -- "$(dirname -- "$0")/.." && pwd)
if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "Usage: bash scripts/probe-u02.sh EVIDENCE_DIR [single|double|permissions]" >&2
    exit 2
fi
variant=${2:-single}
if [[ $variant != single && $variant != double && $variant != permissions ]]; then
    echo "Unknown experiment variant: $variant" >&2
    exit 2
fi
mkdir -p -- "$1"
evidence=$(cd -- "$1" && pwd)
if [[ -n $(ls -A -- "$evidence") ]]; then
    echo "Evidence directory must be empty: $evidence" >&2
    exit 2
fi
work=$(mktemp -d)
stage=inputs
src=
finish() {
    local rc=$?
    trap - EXIT
    set +e
    if [[ -n $src && -d $src ]]; then
        for name in config.log config.status Makefile user/shared/config.h user/shared/Makefile user/v9/Makefile user/v84/Makefile scripts/Makefile; do
            if [[ -f $src/$name ]]; then
                mkdir -p "$evidence/generated/$(dirname "$name")"
                cp "$src/$name" "$evidence/generated/$name"
            fi
        done
        (
            cd "$src"
            for name in user/v9/drbdadm user/v9/drbdsetup user/v9/drbdmeta user/v84/drbdadm-84 user/v84/drbdsetup-84; do
                if [[ -f $name ]]; then
                    file "$name"
                    sha256sum "$name"
                else
                    printf 'NOT BUILT: %s\n' "$name"
                fi
            done
        ) > "$evidence/binaries-observed.txt" 2>&1
    fi
    printf 'stage=%s\nexit_code=%s\n' "$stage" "$rc" > "$evidence/status.txt"
    cat "$evidence/status.txt"
    rm -rf -- "$work"
    exit "$rc"
}
trap finish EXIT
printf 'variant=%s\n' "$variant" | tee "$evidence/variant.txt"
cp "$project/inputs/u00.lock" "$evidence/"
git -C "$project" rev-parse HEAD > "$evidence/project-commit.txt"
cd "$work"
mkdir downloads sdk source
source_name=drbd-utils-9.22.0.tar.gz
sdk_name=openwrt-sdk-25.12.0-kirkwood-generic_gcc-14.3.0_musl_eabi.Linux-x86_64.tar.zst

# Consume exactly the two archives used by this probe, from the existing lock.
for wanted in "$source_name" "$sdk_name"; do
    row=$(awk -F'|' -v name="$wanted" '$1==name {print; n++} END {if(n!=1) exit 1}' "$project/inputs/u00.lock")
    IFS='|' read -r name url sha256 sha512 blob <<< "$row"
    [[ $sha256 =~ ^[a-f0-9]{64}$ ]]
    [[ $blob == - ]]
    if [[ $name == "$source_name" ]]; then
        [[ $sha512 =~ ^[a-f0-9]{128}$ ]]
    fi
    curl --fail --location --proto '=https' --proto-redir '=https' \
        --retry 3 --connect-timeout 20 --max-time 600 \
        --output "downloads/$name" "$url"
    (
        cd downloads
        printf '%s  %s\n' "$sha256" "$name" | sha256sum --check --strict
        sha256sum "$name" | tee -a "$evidence/sha256sums.observed"
        if [[ $sha512 != - ]]; then
            printf '%s  %s\n' "$sha512" "$name" | sha512sum --check --strict
            sha512sum "$name" | tee -a "$evidence/sha512sums.observed"
        fi
    )
done

stage=extract
tar -xzf "downloads/$source_name" -C source
tar --zstd -xf "downloads/$sdk_name" -C sdk
src="$work/source/drbd-utils-9.22.0"
sdkroot="$work/sdk/${sdk_name%.tar.zst}"
[[ -d $src && -d $sdkroot && -x $src/configure && ! -e $src/.git ]]
toolchain="$sdkroot/staging_dir/toolchain-arm_xscale_gcc-14.3.0_musl_eabi"
target=arm-openwrt-linux-muslgnueabi
export PATH="$toolchain/bin:$PATH"
export STAGING_DIR="$sdkroot/staging_dir/target-arm_xscale_musl_eabi"
[[ -d $STAGING_DIR ]]
export CC="$toolchain/bin/$target-gcc"
export AR="$toolchain/bin/$target-ar"
export RANLIB="$toolchain/bin/$target-ranlib"
export LD="$toolchain/bin/$target-ld"
export STRIP="$toolchain/bin/$target-strip"
export CFLAGS='-Os -g -mcpu=xscale -mfloat-abi=soft'
export CPPFLAGS='' LDFLAGS=''
# Do not inherit host pkg-config package metadata or configure cache values.
export PKG_CONFIG=/usr/bin/false
unset CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH LIBRARY_PATH GCC_EXEC_PREFIX \
    COMPILER_PATH PKG_CONFIG_PATH PKG_CONFIG_LIBDIR PKG_CONFIG_SYSROOT_DIR \
    CONFIG_SITE MAKEFLAGS MFLAGS EXTRA_CFLAGS
stage=toolchain
build=$(/usr/bin/gcc -dumpmachine)
[[ $build == x86_64-* ]]
{
    printf 'Build: %s\nHost: %s\nSTAGING_DIR: %s\nCC: %s\nCFLAGS: %s\n' "$build" "$target" "$STAGING_DIR" "$CC" "$CFLAGS"
    "$CC" --version
    [[ $("$CC" -dumpmachine) == "$target" ]]
    [[ $("$CC" -dumpfullversion) == 14.3.0 ]]
    "$CC" -print-sysroot
    "$CC" -print-search-dirs
    "$CC" -v
} 2>&1 | tee "$evidence/toolchain.log"

# A minimal target compile/link separates broken SDK setup from DRBD defects.
# Never run the produced ARM executable.
stage=compiler-smoke
cat > "$work/smoke.c" <<'EOF'
#include <stdio.h>
#include <linux/genetlink.h>
int main(void) { return puts("sdk compile/link probe") < 0; }
EOF
(
    set -x
    "$CC" $CFLAGS "$work/smoke.c" -o "$work/smoke"
    file "$work/smoke"
    "$toolchain/bin/$target-readelf" -h -A -l "$work/smoke"
) 2>&1 | tee "$evidence/compiler-smoke.log"

stage=patch-verify
# The vendored file is exactly the Alpine reference, not a rewritten patch.
patch_name=drop_use_of_GLOB_MAGCHAR.patch
patch_file="$project/patches/001-drop_use_of_GLOB_MAGCHAR.patch"
row=$(awk -F'|' -v name="$patch_name" '$1==name {print; n++} END {if(n!=1) exit 1}' "$project/inputs/u00.lock")
IFS='|' read -r name url sha256 sha512 blob <<< "$row"
[[ $sha512 =~ ^[a-f0-9]{128}$ && $blob =~ ^[a-f0-9]{40}$ ]]
(
    cd "$(dirname "$patch_file")"
    printf '%s  %s\n' "$sha512" "$(basename "$patch_file")" | sha512sum --check --strict
    actual=$(git hash-object --no-filters "$patch_file")
    printf '%s  %s\n' "$actual" "$patch_name"
    [[ $actual == "$blob" ]]
    sha256sum "$patch_file"
) 2>&1 | tee "$evidence/patch-verification.log"
cp "$patch_file" "$evidence/$patch_name"
stage=patch-apply
(
    cd "$src"
    set -x
    # Git apply does not use patch fuzz. Exact context with line offsets is OK.
    # Reject unexpected files/statistics and already-applied or failing hunks.
    stats=$(git apply --numstat "$patch_file")
    printf '%s\n' "$stats"
    [[ $stats == $'20\t15\tuser/v9/drbdadm_parser.c' ]]
    sha256sum user/v9/drbdadm_parser.c
    cp user/v9/drbdadm_parser.c "$work/drbdadm_parser.c.before"
    git apply --check --verbose "$patch_file"
    git apply --verbose "$patch_file"
    git apply --reverse --check --verbose "$patch_file"
    sha256sum user/v9/drbdadm_parser.c
    # Store the actual source delta, treating diff exit 1 as expected.
    rc=0
    diff -u --label a/user/v9/drbdadm_parser.c --label b/user/v9/drbdadm_parser.c \
        "$work/drbdadm_parser.c.before" user/v9/drbdadm_parser.c \
        > "$evidence/applied-source.diff" || rc=$?
    [[ $rc -eq 1 ]]
) 2>&1 | tee "$evidence/patch-apply.log"

if [[ $variant != single ]]; then
    stage=offt-smoke
    cat > "$work/offt-smoke.c" <<'EOF'
#define _GNU_SOURCE
#define _XOPEN_SOURCE 600
#define _FILE_OFFSET_BITS 64
#include <sys/types.h>
#include <stdint.h>
#include <inttypes.h>
#include <stdio.h>
_Static_assert(sizeof(off_t) == 8, "64-bit off_t is required");
_Static_assert((off_t)-1 < 0, "signed off_t is required");
_Static_assert(_Generic((off_t)0, int64_t: 1, default: 0),
               "off_t must match int64_t for SCNd64");
int check_format(FILE *file)
{
    off_t val;
    return fscanf(file, "%" SCNd64, &val);
}
EOF
    (
        set -x
        "$CC" $CFLAGS -Werror=format -c "$work/offt-smoke.c" -o "$work/offt-smoke.o"
        file "$work/offt-smoke.o"
        printf 'PASS: signed 64-bit off_t and SCNd64 type compatibility\n'
    ) 2>&1 | tee "$evidence/offt-smoke.log"
    cp "$work/offt-smoke.c" "$evidence/"
    stage=patch-002-verify
    patch_rel=patches/002-replace-off64_t-with-off_t.patch
    patch_file="$project/$patch_rel"
    cp "$project/inputs/u02-patches.lock" "$evidence/"
    row=$(awk -F'|' -v name="$patch_rel" '$1==name {print; n++} END {if(n!=1) exit 1}' "$project/inputs/u02-patches.lock")
    IFS='|' read -r name upstream sha256 blob <<< "$row"
    [[ $upstream =~ ^[a-f0-9]{40}$ && $sha256 =~ ^[a-f0-9]{64}$ && $blob =~ ^[a-f0-9]{40}$ ]]
    (
        cd "$project"
        printf 'Upstream commit: %s\n' "$upstream"
        printf '%s  %s\n' "$sha256" "$patch_rel" | sha256sum --check --strict
        actual=$(git hash-object --no-filters "$patch_file")
        printf '%s  %s\n' "$actual" "$patch_rel"
        [[ $actual == "$blob" ]]
        sha256sum "$patch_file"
    ) 2>&1 | tee "$evidence/patch-002-verification.log"
    cp "$patch_file" "$evidence/"
    stage=patch-002-apply
    (
        cd "$src"
        set -x
        stats=$(git apply --numstat "$patch_file")
        printf '%s\n' "$stats"
        [[ $stats == $'5\t5\tuser/v9/drbdadm_main.c' ]]
        sha256sum user/v9/drbdadm_main.c
        cp user/v9/drbdadm_main.c "$work/drbdadm_main.c.before"
        git apply --check --verbose "$patch_file"
        git apply --verbose "$patch_file"
        git apply --reverse --check --verbose "$patch_file"
        sha256sum user/v9/drbdadm_main.c
        rc=0
        diff -u --label a/user/v9/drbdadm_main.c --label b/user/v9/drbdadm_main.c \
            "$work/drbdadm_main.c.before" user/v9/drbdadm_main.c \
            > "$evidence/applied-source-002.diff" || rc=$?
        [[ $rc -eq 1 ]]
    ) 2>&1 | tee "$evidence/patch-002-apply.log"
fi

stage=configure
cd "$src"
args=(
    "--build=$build" "--host=$target"
    --prefix=/usr --sbindir=/sbin --sysconfdir=/etc --localstatedir=/var
    --with-distro=generic --with-84support --without-83support
    --without-udev --without-xen --without-pacemaker --without-heartbeat
    --without-rgmanager --without-bashcompletion --without-manual --without-drbdmon
    --with-initscripttype=none --with-systemdunitdir=no
)
printf '%q ' ./configure "${args[@]}" > "$evidence/configure-command.txt"
printf '\n' >> "$evidence/configure-command.txt"
./configure "${args[@]}" 2>&1 | tee "$evidence/configure.log"

stage=make-tools
# Upstream target preserves shared -> v9 -> scripts -> v84 order.
# Serial make keeps the first compiler failure and its context readable.
# Only the verified patches for the selected variant; no install, test, or target execution.
make -j1 tools 2>&1 | tee "$evidence/make.log"

stage=outputs
for name in user/v9/drbdadm user/v9/drbdsetup user/v9/drbdmeta user/v84/drbdadm-84 user/v84/drbdsetup-84; do
    [[ -s $name && -x $name ]]
done
if [[ $variant == permissions ]]; then
    stage=install-audit
    bash "$project/scripts/audit-u0204-install.sh" "$src" "$evidence/install-audit"
fi
stage=complete
printf '%s-patch tools build completed; U02.03 audit, U04 and U07 are still pending.\n' "$variant"
