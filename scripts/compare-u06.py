#!/usr/bin/env python3
"""Observe reproducibility at original ELF, final payload, ADB and APK layers."""
import hashlib
import json
import pathlib
import re
import subprocess
import sys
P = pathlib.Path
project = P(__file__).resolve().parent.parent
work, sdk, out = (P(p).resolve() for p in sys.argv[1:])
out.mkdir(parents=True, exist_ok=True)
base_lock = json.loads((project / "inputs/u04-u05-accepted.lock.json").read_text())
u03 = json.loads((project / "inputs/u03-artifact.lock.json").read_text())
apktool = sdk / "staging_dir/host/bin/apk"

def check(condition, message):
    if not condition:
        raise RuntimeError(message)

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def run(*args):
    return subprocess.run([str(a) for a in args], check=True, text=True, capture_output=True).stdout

def tag(p):
    return [x.decode("ascii") for x in re.findall(rb"(?:build by [ -~]{1,200}|reproducible build, [ -~]{1,100})", p.read_bytes())]

def inventory(root):
    return {"/" + p.relative_to(root).as_posix(): {"sha256":sha(p),"size":p.stat().st_size}
            for p in sorted(root.rglob("*")) if p.is_file() and not p.is_symlink()}

base = work / "baseline/audit"
base_inv = json.loads((base / "inventory.json").read_text())
base_files = {x["path"]:{"sha256":x["sha256"],"size":x["size"]} for x in base_inv}
check(inventory(base / "extracted") == base_files, "baseline extracted inventory")
check(all(base_files[p] == v for p,v in base_lock["final_elf"].items()), "baseline final ELF lock")
check(json.loads((base / "sizes.json").read_text()) == base_lock["sizes"], "baseline size lock")
base_adb = json.loads((base / "apk-adb.json").read_text())
allowed_dirs = {d.get("name","") for d in base_adb["paths"]}
report = {"baseline":{"apk_sha256":u03["apk_sha256"],"original":u03["original_elf_sha256"],
          "files":base_files,"adb":base_adb,"buildtags":{p:tag(base/"extracted"/p.lstrip("/")) for p in base_lock["final_elf"]}}}
for variant in ("A","B"):
    folder = work / variant
    src = folder / "package"
    check((src / "status.txt").read_text().splitlines() == ["stage=complete","exit_code=0"], variant+" U03 build")
    for name in ("u00.lock","u02-patches.lock"):
        check((src/name).read_bytes() == (project/"inputs"/name).read_bytes(), variant+" "+name)
    for p in (project/"package/drbd-utils").rglob("*"):
        if p.is_file():
            check(p.read_bytes() == (src/"recipe"/p.relative_to(project/"package/drbd-utils")).read_bytes(), variant+" recipe "+str(p))
    for p in (project/"patches").glob("*.patch"):
        check(p.read_bytes() == (src/"recipe/patches"/p.name).read_bytes(),variant+" patch "+p.name)
    apk = src / "apk" / u03["apk_name"]
    digest = sha(apk)
    check((src/"apk-sha256sums.txt").read_text().split() == [digest,u03["apk_name"]],variant+" APK SHA")
    run(apktool,"--allow-untrusted","verify",apk)
    raw = run(apktool,"adbdump","--format","json",apk)
    adb = json.loads(raw)
    (out/(variant+"-adb.json")).write_text(raw)
    check(all(adb["info"][k] == base_adb["info"][k] for k in ("name","version","arch","license","depends","provides")),variant+" package identity")
    paths = []
    for d in adb["paths"]:
        name = d.get("name","")
        check(name in allowed_dirs,variant+" unexpected dir "+name)
        for f in d.get("files",[]):
            n = f["name"]
            check(n not in ("",".","..") and "/" not in n and "target" not in f,variant+" unsafe entry")
            paths.append("/"+(name+"/" if name else "")+n)
    check(len(paths)==len(base_files) and set(paths)==set(base_files),variant+" file whitelist")
    root = out / (variant+"-extracted")
    root.mkdir()
    run(apktool,"--allow-untrusted","extract","--no-chown","--destination",root,apk)
    check(not any(p.is_symlink() or (not p.is_file() and not p.is_dir()) for p in root.rglob("*")),variant+" safe extracted types")
    files = inventory(root)
    check(set(files)==set(base_files),variant+" extracted whitelist")
    original = {}
    for n in u03["original_elf_sha256"]:
        s = (src/(n+".elf.txt")).read_text()
        hashes = re.findall(r"^([a-f0-9]{64})  .*"+re.escape(n)+r"$",s,re.M)
        check(len(hashes)==1,variant+" original hash "+n)
        original[n]=hashes[0]
    report[variant]={"apk_sha256":digest,"apk_bytes":apk.stat().st_size,"original":original,
                     "files":files,"adb":adb,"buildtags":{p:tag(root/p.lstrip("/")) for p in base_lock["final_elf"]}}
    for p,t in report[variant]["buildtags"].items():
        print("BUILDTAG",variant,p,json.dumps(t),flush=True)
def changes(a,b,path=""):
    if isinstance(a,dict) and isinstance(b,dict):
        for k in sorted(a.keys()|b.keys()):
            yield from changes(a.get(k),b.get(k),path+"/"+k)
    elif isinstance(a,list) and isinstance(b,list) and len(a)==len(b):
        for i,(x,y) in enumerate(zip(a,b)):
            yield from changes(x,y,path+"/"+str(i))
    elif a!=b:
        yield {"path":path,"left":a,"right":b}

for x,y in (("A","B"),("baseline","A"),("baseline","B")):
    a,b=report[x],report[y]
    delta={k:list(changes(a[k],b[k])) for k in ("original","files","adb","buildtags")}
    eq=a["apk_sha256"]==b["apk_sha256"]
    key=x+"-"+y
    (out/(key+"-diff.json")).write_text(json.dumps(delta,indent=2)+"\n")
    print("COMPARE",key,"APK_IDENTICAL="+str(eq),"original_fields_changed="+str(len(delta["original"])),
          "payload_files_changed="+str(sum(a["files"][p]!=b["files"][p] for p in base_files)),
          "ADB_fields_changed="+str(len(delta["adb"])),flush=True)
    for p in base_files:
        print("PAYLOAD",key,p,"IDENTICAL" if a["files"][p]==b["files"][p] else "DIFFERENT",
              a["files"][p]["sha256"],b["files"][p]["sha256"])
    for item in delta["adb"]:
        print("ADB_DIFF",key,json.dumps(item))
for name in ("host-packages.txt","package/sdk.config","environment.txt"):
    a=(work/"A"/name).read_text()
    b=(work/"B"/name).read_text()
    print("ENV_COMPARE",name,"IDENTICAL" if a==b else "DIFFERENT")
    if a!=b:
        import difflib
        (out/(name.replace("/","-")+".diff")).write_text("".join(difflib.unified_diff(a.splitlines(True),b.splitlines(True),fromfile="A",tofile="B")))
(out/"comparison.json").write_text(json.dumps(report,indent=2)+"\n")
print("OBSERVATION COMPLETE: reproducibility is a separate result, not implied by successful execution")
