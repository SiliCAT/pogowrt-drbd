#!/usr/bin/env bash
# U02.04: inspect real upstream installation under fakeroot only; no APK.
set -euo pipefail
export LC_ALL=C
umask 022
if [[ $# -ne 2 ]]; then
    echo "Usage: bash audit-u0204-install.sh BUILT_SOURCE EVIDENCE_DIR" >&2
    exit 2
fi
src=$(realpath -- "$1")
mkdir -p -- "$2"
evidence=$(realpath -- "$2")
[[ -d $src/user/v9 && -d $src/user/v84 && -f $src/config.status ]]
[[ $(id -u) -ne 0 ]]
command -v fakeroot
getent group haclient | tee "$evidence/haclient-group.txt"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/absent" "$work/present" "$work/direct" "$work/no-group"
# Exercise the exact upstream lookup without changing system NSS for the absent case.
cat > "$work/no-group/getent" <<'EOF'
#!/bin/sh
if [ "$#" -eq 2 ] && [ "$1" = group ] && [ "$2" = haclient ]; then
    exit 2
fi
exec /usr/bin/getent "$@"
EOF
chmod 0755 "$work/no-group/getent"
cat > "$work/check-stage.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
src=$1
dest=$2
mode=$3
out=$4
umask 022
paths=(sbin/drbdadm sbin/drbdsetup sbin/drbdmeta lib/drbd/drbdadm-84 lib/drbd/drbdsetup-84)
sources=(user/v9/drbdadm user/v9/drbdsetup user/v9/drbdmeta user/v84/drbdadm-84 user/v84/drbdsetup-84)
[[ $dest != / && -d $dest && -z $(ls -A "$dest") ]]
[[ $(id -u) == 0 ]] # simulated by fakeroot, never actual root (outer script checks)
if [[ $mode == direct ]]; then
    # Equivalent to OpenWrt INSTALL_DIR / INSTALL_BIN, not a package recipe.
    install -d -m0755 "$dest/sbin" "$dest/lib/drbd"
    for i in "${!paths[@]}"; do
        install -m0755 "$src/${sources[i]}" "$dest/${paths[i]}"
    done
else
    if [[ $mode == absent ]]; then
        if getent group haclient; then exit 1; fi
    else
        getent group haclient
    fi
    make -C "$src" -j1 DESTDIR="$dest" install
fi
find "$dest" -mindepth 1 -printf '%y %m %U:%G /%P -> %l\n' | sort | tee "$out/inventory-$mode.txt"
find "$dest" -type f -perm /6000 -printf '%m %U:%G /%P\n' | sort | tee "$out/special-modes-$mode.txt"
for i in "${!paths[@]}"; do
    f="$dest/${paths[i]}"
    [[ -f $f && ! -L $f ]]
    cmp "$src/${sources[i]}" "$f"
    expected=755
    gid=0
    if [[ $mode == present ]]; then
        case "${paths[i]}" in
            sbin/drbdsetup|sbin/drbdmeta|lib/drbd/drbdsetup-84)
                expected=4750
                gid=$(getent group haclient | cut -d: -f3)
                ;;
        esac
    fi
    stat -c '%a %u:%g %n' "$f"
    [[ $(stat -c '%a %u:%g' "$f") == "$expected 0:$gid" ]]
done
if [[ $mode == direct ]]; then
    printf '/%s\n' "${paths[@]}" | sort > "$out/expected-direct-files.txt"
    find "$dest" -type f -printf '/%P\n' | sort > "$out/actual-direct-files.txt"
    diff -u "$out/expected-direct-files.txt" "$out/actual-direct-files.txt"
    [[ -z $(find "$dest" -mindepth 1 ! -type d ! -type f -print -quit) ]]
    [[ ! -s $out/special-modes-direct.txt ]]
elif [[ $mode == absent ]]; then
    [[ ! -s $out/special-modes-absent.txt ]]
else
    [[ $(wc -l < "$out/special-modes-present.txt") -eq 3 ]]
fi
printf 'PASS: %s installation audit\n' "$mode"
EOF
# Host shell sees a normal user; fakeroot simulates metadata within each case.
# Preserve the same process environment for install and stat.
PATH="$work/no-group:$PATH" fakeroot -- bash "$work/check-stage.sh" "$src" "$work/absent" absent "$evidence" 2>&1 | tee "$evidence/install-absent.log"
fakeroot -- bash "$work/check-stage.sh" "$src" "$work/present" present "$evidence" 2>&1 | tee "$evidence/install-present.log"
fakeroot -- bash "$work/check-stage.sh" "$src" "$work/direct" direct "$evidence" 2>&1 | tee "$evidence/install-direct.log"
printf 'PASS: all three installation cases\n'
