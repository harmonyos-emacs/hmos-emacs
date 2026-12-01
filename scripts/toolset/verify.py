#!/usr/bin/env python3
"""Verify the checked-in toolset metadata against the built HAP artifacts."""
import argparse, hashlib, json, os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ABI = "arm64-v8a"
ARCH = "aarch64"
STUB = os.path.join(ROOT, "build/native-exec", ARCH)
LIBS = os.path.join(ROOT, "app/entry/libs", ABI)
READELF = shutil.which("readelf")
errors = []

def err(msg):
    errors.append(msg)

def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)

def needed(path):
    if not READELF:
        return []
    try:
        out = subprocess.check_output([READELF, "-d", path], text=True,
                                      stderr=subprocess.DEVNULL)
    except subprocess.CalledProcessError:
        err(f"{path}: readelf failed")
        return []
    return re.findall(r"Shared library: \[([^]]+)\]", out)

def check_tool(name, ts):
    tp = os.path.join(ROOT, "toolset/tools", name, "tool.json")
    if not os.path.isfile(tp):
        return err(f"{name}: missing tool.json")
    t = load(tp)
    for key in ("schema", "name", "version", "kind", "source", "exec"):
        if key not in t:
            err(f"{name}: missing {key}")
    if t.get("name") != name:
        err(f"{name}: name mismatch")
    src = t.get("source", {})
    for key in ("url", "sha256", "license", "license_file"):
        if not src.get(key):
            err(f"{name}: source.{key} missing")
    archive = src.get("archive")
    if archive:
        ap = os.path.join(ROOT, archive)
        if not os.path.isfile(ap):
            err(f"{name}: archive missing {archive}")
        elif src.get("sha256") not in (None, "local") and sha256(ap) != src["sha256"]:
            err(f"{name}: archive sha256 mismatch")
    entries = t.get("exec", {}).get("entries", [])
    seen = set()
    used = set()
    total = 0
    for e in entries:
        stub, lib = e.get("stub"), e.get("lib")
        if not stub or not lib:
            err(f"{name}: bad entry {e}")
            continue
        if stub in seen:
            err(f"{name}: duplicate stub {stub}")
        seen.add(stub)
        sp = os.path.join(STUB, stub)
        lp = os.path.join(LIBS, lib)
        if not os.path.isfile(sp):
            err(f"{name}: missing stub {sp}")
        else:
            lines = open(sp, encoding="utf-8", errors="replace").read().splitlines()
            if len(lines) < 2 or lines[0] != "OHOS-BUNDLE/1" or lines[1] != lib:
                err(f"{name}: bad stub {stub}")
        if not os.path.isfile(lp):
            err(f"{name}: missing lib {lp}")
        else:
            used.add(lp)
            for dep in needed(lp):
                if dep not in ts.get("system_libs", []):
                    err(f"{name}: undeclared NEEDED {dep} in {lib}")
    for artifact in t.get("artifacts", []):
        ap = os.path.join(LIBS, artifact)
        if not os.path.isfile(ap):
            err(f"{name}: missing artifact {artifact}")
        else:
            used.add(ap)
    for lp in used:
        try:
            blob = open(lp, "rb").read()
            if b"/home/song/Desktop/emacs-hmos" in blob:
                err(f"{name}: build-host path in {os.path.basename(lp)}")
        except OSError:
            pass
    total = sum(os.path.getsize(p) for p in used)
    budget = t.get("size_budget_bytes")
    if budget and total > budget:
        err(f"{name}: size {total} > budget {budget}")
    return {"name": name, "version": t.get("version"), "kind": t.get("kind"),
            "libs": sorted(os.path.basename(p) for p in used),
            "stub_count": len(seen), "size": total}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write-runtime", metavar="PATH")
    args = ap.parse_args()
    ts = load(os.path.join(ROOT, "toolset/toolset.json"))
    if ts.get("schema") != 1:
        err("toolset: schema != 1")
    if ts.get("abi") != ABI:
        err(f"toolset: abi {ts.get('abi')} != {ABI}")
    rows = []
    for name in ts.get("tools", []):
        row = check_tool(name, ts)
        if row:
            rows.append(row)
    total = sum(r["size"] for r in rows)
    if ts.get("budget_bytes") and total > ts["budget_bytes"]:
        err(f"toolset: size {total} > budget {ts['budget_bytes']}")
    # A few invariants that catch build drift.
    for lib in ("libohos_exec_preload.so",):
        if not os.path.isfile(os.path.join(LIBS, lib)):
            err(f"missing runtime artifact {lib}")
    if errors:
        for e in errors:
            print("ERROR", e, file=sys.stderr)
        print(f"toolset verify: {len(errors)} error(s)", file=sys.stderr)
        return 1
    print(f"toolset verify: {len(rows)} tools, {sum(r['stub_count'] for r in rows)} stubs, "
          f"{total} bytes, 0 errors")
    if args.write_runtime:
        manifest = {"schema": 1, "id": ts.get("id"), "version": ts.get("version"),
                    "abi": ABI, "tools": rows}
        os.makedirs(os.path.dirname(os.path.abspath(args.write_runtime)), exist_ok=True)
        with open(args.write_runtime, "w", encoding="utf-8") as f:
            json.dump(manifest, f, indent=2, ensure_ascii=False)
            f.write("\n")
        print(f"runtime manifest: {args.write_runtime}")
    return 0

if __name__ == "__main__":
    sys.exit(main())
