#!/usr/bin/env bash
# First native OpenWrt SDK package build; no target install or execution.
set -euo pipefail
export LC_ALL=C TZ=UTC
umask 022
project=$(cd -- "$(dirname -- "$0")/.." && pwd)
[[ $# -eq 1 ]]
mkdir -p "$1"
evidence=$(cd "$1" && pwd)
[[ -z $(ls -A "$evidence") ]]
work=$(mktemp -d)
stage=inputs
sdkroot=
finish() {
    local rc=$?
    trap - EXIT
    set +e
    if [[ -n $sdkroot && -d $sdkroot ]]; then
        [[ ! -f $sdkroot/.config ]] || cp "$sdkroot/.config" "$evidence/sdk.config"
        if [[ -d $sdkroot/build_dir ]]; then
            while IFS= read -r -d '' f; do
                rel="${f#"$sdkroot"/}"
                mkdir -p "$evidence/generated/$(dirname "$rel")"
                cp "$f" "$evidence/generated/$rel"
            done < <(find "$sdkroot/build_dir" -type f \( -name config.log -o -name config.status -o -path '*/drbd-utils-9.22.0/user/shared/config.h' \) -print0)
        fi
    fi
    printf 'stage=%s\nexit_code=%s\n' "$stage" "$rc" | tee "$evidence/status.txt"
    rm -rf "$work"
    exit "$rc"
}
trap finish EXIT
cp "$project/inputs/"*.lock "$evidence/"
git -C "$project" rev-parse HEAD | tee "$evidence/project-commit.txt"
cd "$work"
source_name=drbd-utils-9.22.0.tar.gz
sdk_name=openwrt-sdk-25.12.0-kirkwood-generic_gcc-14.3.0_musl_eabi.Linux-x86_64.tar.zst
for wanted in "$source_name" "$sdk_name"; do
    row=$(awk -F'|' -v name="$wanted" '$1==name {print; n++} END {if(n!=1) exit 1}' "$project/inputs/u00.lock")
    IFS='|' read -r name url sha256 sha512 blob <<< "$row"
    [[ $sha256 =~ ^[a-f0-9]{64}$ && $blob == - ]]
    curl --fail --location --proto '=https' --proto-redir '=https' \
        --retry 3 --connect-timeout 20 --max-time 600 --output "$name" "$url"
    printf '%s  %s\n' "$sha256" "$name" | sha256sum --check --strict
    sha256sum "$name" | tee -a "$evidence/sha256sums.observed"
    if [[ $name == "$source_name" ]]; then
        [[ $sha512 =~ ^[a-f0-9]{128}$ ]]
        printf '%s  %s\n' "$sha512" "$name" | sha512sum --check --strict
    fi
done
stage=patch-inputs
p1="$project/patches/001-drop_use_of_GLOB_MAGCHAR.patch"
p2="$project/patches/002-replace-off64_t-with-off_t.patch"
row=$(awk -F'|' '$1=="drop_use_of_GLOB_MAGCHAR.patch" {print; n++} END {if(n!=1) exit 1}' "$project/inputs/u00.lock")
IFS='|' read -r name url sha256 sha512 blob <<< "$row"
printf '%s  %s\n' "$sha512" "$p1" | sha512sum --check --strict
[[ $(git hash-object --no-filters "$p1") == "$blob" ]]
row=$(awk -F'|' '$1=="patches/002-replace-off64_t-with-off_t.patch" {print; n++} END {if(n!=1) exit 1}' "$project/inputs/u02-patches.lock")
IFS='|' read -r name upstream sha256 blob <<< "$row"
printf '%s  %s\n' "$sha256" "$p2" | sha256sum --check --strict
[[ $(git hash-object --no-filters "$p2") == "$blob" ]]
sha256sum "$p1" "$p2" | tee "$evidence/patch-sha256sums.txt"

stage=sdk-extract
tar --zstd -xf "$sdk_name"
sdkroot="$work/${sdk_name%.tar.zst}"
[[ -d $sdkroot && -f $sdkroot/Makefile ]]
stage=package-stage
pkg="$sdkroot/package/drbd-utils"
[[ ! -e $pkg ]]
mkdir -p "$pkg/patches" "$sdkroot/dl"
cp -a "$project/package/drbd-utils/." "$pkg/"
cp "$p1" "$p2" "$pkg/patches/"
cp "$source_name" "$sdkroot/dl/"
cp -a "$pkg" "$evidence/recipe"
cd "$sdkroot"
# Use the SDK's own toolchain and base libc metadata; no external feed updates.
touch .config
# Retain the build tree until ELF and configure evidence has been collected.
sed -i '/^CONFIG_PACKAGE_drbd-utils=/d; /^# CONFIG_PACKAGE_drbd-utils is not set$/d; /^CONFIG_ALL_NONSHARED=/d; /^CONFIG_ALL_KMODS=/d; /^CONFIG_ALL=/d; /^CONFIG_AUTOREMOVE=/d; /^# CONFIG_AUTOREMOVE is not set$/d' .config
printf '\n# CONFIG_ALL_NONSHARED is not set\n# CONFIG_ALL_KMODS is not set\n# CONFIG_ALL is not set\n# CONFIG_AUTOREMOVE is not set\nCONFIG_PACKAGE_drbd-utils=m\n' >> .config
stage=sdk-config
make -j1 defconfig V=s 2>&1 | tee "$evidence/defconfig.log"
grep -Fx 'CONFIG_PACKAGE_drbd-utils=m' .config
grep -Fx '# CONFIG_AUTOREMOVE is not set' .config
stage=package-compile
make -j1 package/drbd-utils/compile V=s 2>&1 | tee "$evidence/package-build.log"
stage=apk-output
mapfile -d '' packages < <(find bin -type f -name 'drbd-utils-*.apk' -print0)
printf 'APK candidates: %s\n' "${#packages[@]}"
printf '  %s\n' "${packages[@]}"
[[ ${#packages[@]} -eq 1 && -s ${packages[0]} ]]
mkdir -p "$evidence/apk"
cp "${packages[0]}" "$evidence/apk/"
(cd "$evidence/apk" && sha256sum -- *.apk) | tee "$evidence/apk-sha256sums.txt"
stage=source-output
mapfile -d '' sources < <(find build_dir -type d -name drbd-utils-9.22.0 -print0)
printf 'Source directory candidates: %s\n' "${#sources[@]}"
printf '  %s\n' "${sources[@]}"
[[ ${#sources[@]} -eq 1 ]]
src="${sources[0]}"
readelf="$sdkroot/staging_dir/toolchain-arm_xscale_gcc-14.3.0_musl_eabi/bin/arm-openwrt-linux-muslgnueabi-readelf"
stage=readelf-tool
printf 'readelf: %s\n' "$readelf"
[[ -x $readelf ]]
for name in user/v9/drbdadm user/v9/drbdsetup user/v9/drbdmeta user/v84/drbdadm-84 user/v84/drbdsetup-84; do
    stage="elf-${name##*/}"
    printf 'Collecting ELF evidence: %s\n' "$src/$name"
    [[ -s $src/$name && -x $src/$name ]]
    (
        file "$src/$name"
        sha256sum "$src/$name"
        "$readelf" -h -A -l -d "$src/$name"
    ) | tee "$evidence/${name##*/}.elf.txt"
done
stage=complete
printf 'Native SDK package build finished; U03/U04/U05 audit still required.\n'
