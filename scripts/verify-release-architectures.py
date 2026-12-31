#!/usr/bin/env python3
"""Verify actual distributable SonicFlow Mach-O slices, plus final ZIP unpack parity."""
import argparse, hashlib, json, os, pathlib, subprocess
P = pathlib.Path
REQUIRED = {"arm64", "x86_64"}
EXECUTABLES = {"Contents/MacOS/SonicFlow", "Contents/MacOS/sonicflow-cli"}
def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()
def scan(root):
    root = root.resolve(strict=True)
    if not root.is_dir():
        raise ValueError("App must be a directory")
    records = {}
    for base, dirs, files in os.walk(root, followlinks=False):
        for name in dirs + files:
            path = P(base) / name
            if path.is_symlink():
                target = path.resolve(strict=True)
                if root != target and root not in target.parents:
                    raise ValueError(f"Bundle symlink escapes app: {path.relative_to(root)}")
                continue
            if not path.is_file():
                continue
            description = subprocess.check_output(["/usr/bin/file", "-b", str(path)], text=True)
            rel = path.relative_to(root).as_posix()
            if "Mach-O" not in description:
                if rel in EXECUTABLES:
                    raise ValueError(f"Required executable is not Mach-O: {rel}")
                continue
            for required in sorted(REQUIRED):
                subprocess.run(["/usr/bin/lipo", "-verify_arch", required, str(path)], check=True)
            arch = sorted(subprocess.check_output(["/usr/bin/lipo", "-archs", str(path)], text=True).split())
            if not REQUIRED.issubset(arch):
                raise ValueError(f"Missing required slices: {rel}")
            records[rel] = {"architectures": arch, "sha256": digest(path), "bytes": path.stat().st_size}
    if not EXECUTABLES.issubset(records):
        raise ValueError("Required main or CLI executable missing, symlinked, or not Mach-O")
    return records
def main():
    p = argparse.ArgumentParser()
    p.add_argument("app", type=P)
    p.add_argument("--compare", type=P, help="Original stapled app; same every Mach-O path, architectures, SHA and size")
    p.add_argument("--zip", type=P, help="Final actual archive for SHA receipt; requires unpack compare")
    a = p.parse_args()
    if bool(a.zip) != bool(a.compare):
        p.error("--zip and --compare must be supplied together")
    records = scan(a.app)
    if a.compare and records != scan(a.compare):
        raise ValueError("Unpacked final ZIP Mach-O inventory differs from source app")
    result = {"status": "PASS", "requiredArchitectures": sorted(REQUIRED), "machOCount": len(records),
              "machOFiles": records, "finalZIPUnpackedMachOParity": bool(a.compare),
              "zipSHA256": digest(a.zip) if a.zip else None}
    print(json.dumps(result, sort_keys=True, indent=2))
if __name__ == "__main__":
    main()
