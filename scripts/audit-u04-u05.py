#!/usr/bin/env python3
"""Audit a frozen U03 artifact with native SDK host tools; never install or execute ARM."""
import hashlib
import json
import pathlib
import re
import stat
import subprocess
import sys

P = pathlib.Path
project = P(__file__).resolve().parent.parent
if len(sys.argv) not in (4, 5):
    raise SystemExit("usage: audit-u04-u05.py SOURCE SDK OUT [LOCK]")
lock_path = P(sys.argv[4]).resolve() if len(sys.argv) == 5 else project / "inputs/u03-artifact.lock.json"
lock = json.loads(lock_path.read_text())
source, sdk, out = map(lambda p: P(p).resolve(), sys.argv[1:4])
out.mkdir(parents=True, exist_ok=True)
src = source / "package"
apk = src / "apk" / lock["apk_name"]
hostapk = sdk / "staging_dir/host/bin/apk"
readelf = sdk / "staging_dir/toolchain-arm_xscale_gcc-14.3.0_musl_eabi/bin/arm-openwrt-linux-muslgnueabi-readelf"
elfs = ["sbin/drbdadm", "sbin/drbdsetup", "sbin/drbdmeta",
        "lib/drbd/drbdadm-84", "lib/drbd/drbdsetup-84"]
configs = ["etc/drbd.conf", "etc/drbd.d/global_common.conf"]
license_path = "usr/share/licenses/drbd-utils/COPYING"
business = set(elfs + configs + [license_path])
meta_dir = "lib/apk/packages"
metadata = {f"{meta_dir}/drbd-utils.{s}" for s in ("list", "conffiles", "conffiles_static")}
expected = business | metadata
allowed_dirs = {str(P(p).parent) for p in expected}
allowed_dirs |= {str(a) for p in expected for a in P(p).parents}
allowed_dirs.add("")

def require(ok, msg):
    if not ok:
        raise RuntimeError(msg)
    print("PASS:", msg, flush=True)

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def run(args, path):
    result = subprocess.run([str(x) for x in args], text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE)
    path.write_text(result.stdout)
    path.with_suffix(path.suffix + ".stderr").write_text(result.stderr)
    if result.returncode:
        raise RuntimeError(f"{args[0]} failed ({result.returncode}): {result.stderr}")
    return result.stdout

def elf_check(s, label, original=False):
    require(bool(re.search(r"Class:\s+ELF32\b", s)), label + " ELF32")
    require(bool(re.search(r"Data:.*little endian", s)), label + " little endian")
    require(bool(re.search(r"Machine:\s+ARM\b", s)), label + " ARM")
    require(bool(re.search(r"Flags:.*Version5 EABI.*soft-float ABI", s)), label + " EABI5 soft-float")
    require("[Requesting program interpreter: /lib/ld-musl-arm.so.1]" in s, label + " musl interpreter")
    require(set(re.findall(r"\(NEEDED\).*Shared library: \[([^]]+)\]", s)) ==
            {"libc.so", "libgcc_s.so.1"}, label + " NEEDED")
    require(not re.search(r"\((?:RPATH|RUNPATH|TEXTREL)\)|\(FLAGS\).*TEXTREL", s),
            label + " no RPATH/RUNPATH/TEXTREL")
    require(bool(re.search(r"GNU_STACK[^\n]*\bRW\s+0x", s)), label + " non-executable stack")
    require("GNU_RELRO" in s and "(BIND_NOW)" in s, label + " RELRO/NOW")
    arch = re.findall(r"Tag_CPU_arch:\s*(\S+)", s)
    if original or arch:
        require(arch == ["v5TE"], label + " CPU attributes v5TE")
    else:
        print("OBSERVED:", label, "no CPU attribute section after strip; original evidence establishes v5TE, U07 confirms execution")
    require(not re.search(r"Tag_ABI_VFP_args:.*VFP registers", s), label + " no hard-float attribute")
    print("OBSERVED:", label, re.search(r"Type:.*", s).group(0))

def check_acl(acl, mode, label):
    require(acl.get("user") == "root" and acl.get("group") == "root", label + " archive root:root")
    require(acl.get("mode") == mode, label + f" archive mode {mode:04o}")
    require(not acl.get("xattrs"), label + " no xattrs")

print("STAGE: provenance", flush=True)
require((src / "project-commit.txt").read_text().strip() == lock["commit"], "U03 commit")
require((src / "status.txt").read_text().splitlines() == ["stage=complete", "exit_code=0"], "U03 completed")
require(sha(apk) == lock["apk_sha256"], "frozen APK SHA256")
require((src / "apk-sha256sums.txt").read_text().split() == [lock["apk_sha256"], lock["apk_name"]],
        "U03 recorded APK SHA256")
for name in ("u00.lock", "u02-patches.lock"):
    require((src / name).read_bytes() == (project / "inputs" / name).read_bytes(), name + " identical")
for path in ["Makefile", "files/drbd.conf", "files/global_common.conf"]:
    require((src / "recipe" / path).read_bytes() ==
            (project / "package/drbd-utils" / path).read_bytes(), "recipe " + path)
for p in (project / "patches").glob("*.patch"):
    require((src / "recipe/patches" / p.name).read_bytes() == p.read_bytes(), "patch " + p.name)

if "compile_epoch" in lock:
    log = (src / "package-build.log").read_text()
    epochs = re.findall(r'WANT_DRBD_REPRODUCIBLE_BUILD=1\s+SOURCE_DATE_EPOCH="([0-9]+)"', log)
    require(bool(epochs) and set(epochs) == {str(lock["compile_epoch"])}, "C/D native compile epoch")

print("STAGE: U04.01 original evidence", flush=True)
for name, digest in lock["original_elf_sha256"].items():
    s = (src / f"{name}.elf.txt").read_text()
    require(bool(re.search(r"^" + digest + r"  .*" + re.escape(name) + r"$", s, re.M)),
            name + " recorded original SHA256")
    elf_check(s, name + " original", original=True)

print("STAGE: U05.01 APK metadata", flush=True)
run([hostapk, "--version"], out / "apk-version.txt")
run([hostapk, "--allow-untrusted", "verify", apk], out / "apk-verify.txt")
raw = run([hostapk, "adbdump", "--format", "json", apk], out / "apk-adb.json")
adb = json.loads(raw)
info = adb["info"]
for k, v in {"name":"drbd-utils", "version":"9.22.0-r1", "arch":"arm_xscale",
             "license":"GPL-2.0-or-later", "depends":["libc"], "provides":["drbd-utils-any"]}.items():
    require(info.get(k) == v, "APK info " + k + "=" + str(v))
require(not adb.get("triggers"), "no APK triggers")
files = {}
dirs = set()
for directory in adb["paths"]:
    name = directory.get("name", "")
    require(name in allowed_dirs and name not in dirs, "archive directory " + repr(name))
    dirs.add(name)
    check_acl(directory["acl"], 0o755, "directory " + repr(name))
    for f in directory.get("files", []):
        base = f["name"]
        require(base not in ("", ".", "..") and "/" not in base, "safe file basename " + base)
        path = (name + "/" if name else "") + base
        require(path in expected and path not in files, "whitelist " + path)
        require("target" not in f, path + " regular file, not link/device")
        check_acl(f["acl"], 0o755 if path in elfs else 0o644, path)
        files[path] = f
require(set(files) == expected, "exact 8 business + 3 framework file whitelist")
print("STAGE: U05.05 lifecycle script inspection", flush=True)
post = [
    '#!/bin/sh',
    '[ "${IPKG_NO_SCRIPT}" = "1" ] && exit 0',
    '[ -s ${IPKG_INSTROOT}/lib/functions.sh ] || exit 0',
    '. ${IPKG_INSTROOT}/lib/functions.sh',
    'export root="${IPKG_INSTROOT}"',
    'export pkgname="drbd-utils"',
    'add_group_and_user',
    'default_postinst',
]
pre = [post[0], *post[2:6], "default_prerm"]
scripts = adb["scripts"]
wanted_scripts = {"post-install":post, "post-upgrade":[post[0], "export PKG_UPGRADE=1", *post[1:]],
                  "pre-deinstall":pre}
require(set(scripts) == set(wanted_scripts), "exact standard lifecycle script types")
for name, lines in wanted_scripts.items():
    body = scripts[name]
    (out / f"script-{name}.txt").write_text(body)
    require(body.splitlines() == lines, name + " matches pinned OpenWrt generated template")

print("STAGE: U05.02/03 isolated extraction", flush=True)
root = out / "extracted"
root.mkdir()
run([hostapk, "--allow-untrusted", "extract", "--no-chown", "--destination", root, apk],
    out / "apk-extract.txt")
actual = set()
for p in sorted(root.rglob("*")):
    rel = p.relative_to(root).as_posix()
    st = p.lstat()
    require(not stat.S_ISLNK(st.st_mode), rel + " not a symlink")
    require(stat.S_ISREG(st.st_mode) or stat.S_ISDIR(st.st_mode), rel + " safe type")
    if p.is_dir():
        require(rel in allowed_dirs, "extracted directory " + rel)
        continue
    actual.add(rel)
    require(rel in files, "extracted whitelist " + rel)
    require(stat.S_IMODE(st.st_mode) == files[rel]["acl"]["mode"], rel + " extracted mode")
    require(st.st_size == files[rel]["size"], rel + " extracted size")
    h = files[rel]["hash"]
    algorithm = {40:"sha1", 64:"sha256", 128:"sha512"}.get(len(h))
    require(algorithm is not None and hashlib.new(algorithm, p.read_bytes()).hexdigest() == h,
            rel + " archive content hash")
require(actual == expected, "extracted exact file whitelist")

print("STAGE: U05.04 conffiles", flush=True)
for path in configs:
    require((root / path).read_bytes() ==
            (project / "package/drbd-utils/files" / P(path).name).read_bytes(), path + " exact recipe")
require((root / (meta_dir + "/drbd-utils.list")).read_text().split() == sorted("/" + p for p in business),
        "framework filelist")
require(set((root / (meta_dir + "/drbd-utils.conffiles")).read_text().split()) ==
        {"/" + p for p in configs}, "conffiles exact paths")
rows = [line.split() for line in (root / (meta_dir + "/drbd-utils.conffiles_static")).read_text().splitlines()]
require(len(rows) == 2 and dict(rows) == {"/" + p:sha(root / p) for p in configs},
        "conffiles_static SHA256")
require(b"GNU GENERAL PUBLIC LICENSE" in (root / license_path).read_bytes(), "GPL license present")

print("STAGE: U04.02 final ELF", flush=True)
if "final_elf_sha256" in lock:
    require(set(lock["final_elf_sha256"]) == {"/" + p for p in elfs}, "C/D final ELF lock coverage")
inventory = []
for path in sorted(expected):
    p = root / path
    inventory.append({"path":"/" + path, "size":p.stat().st_size, "sha256":sha(p),
                      "mode":f"{files[path]['acl']['mode']:04o}", "owner":"root:root"})
    if path in elfs:
        run(["file", p], out / (p.name + ".file.txt"))
        s = run([readelf, "-h", "-A", "-l", "-d", p], out / (p.name + ".elf.txt"))
        elf_check(s, p.name + " final")
        if "final_elf_sha256" in lock:
            require(sha(p) == lock["final_elf_sha256"]["/" + path], p.name + " C/D final SHA256")
        if "buildtag" in lock:
            tags = re.findall(rb"(?:build by [ -~]{1,200}|reproducible build, [ -~]{1,100})", p.read_bytes())
            require(tags == [lock["buildtag"].encode("ascii")], p.name + " C/D reproducible buildtag")
        print("OBSERVED:", path, p.stat().st_size, "bytes", sha(p))
(out / "inventory.json").write_text(json.dumps(inventory, indent=2) + "\n")
sizes = {"apk_bytes":apk.stat().st_size, "adb_installed_size":info.get("installed-size"),
         "payload_bytes":sum(x["size"] for x in inventory),
         "business_bytes":sum(x["size"] for x in inventory if x["path"][1:] in business),
         "elf_bytes":sum((root / p).stat().st_size for p in elfs)}
(out / "sizes.json").write_text(json.dumps(sizes, indent=2) + "\n")
print("OBSERVED:", json.dumps(sizes))
print("PASS: U04/U05 static audit contract; no target install or runtime execution")
