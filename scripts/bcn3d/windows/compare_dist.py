"""Compare a PyInstaller distribution with a reference installation (e.g. the published Stratos 2.3.0
extracted with 7-Zip) and list the files that are missing or extra, grouped by folder.

Usage: python compare_dist.py <dist\\BCN3D-Stratos> <reference folder>
"""
import sys
from collections import Counter
from pathlib import Path

# Folders whose content legitimately changes between Stratos versions (profiles, materials, UI...).
VOLATILE = ("share/cura/resources/", "share/cura/plugins/", "cura/", "$pluginsdir/")


def files(root: Path):
    return {p.relative_to(root).as_posix().lower() for p in root.rglob("*") if p.is_file()}


def group(paths):
    return Counter(p.rsplit("/", 1)[0] if "/" in p else "(root)" for p in paths)


def main():
    dist, ref = Path(sys.argv[1]), Path(sys.argv[2])
    d, r = files(dist), files(ref)
    missing = sorted(p for p in r - d if not p.startswith(VOLATILE) and p != "uninstall.exe.nsis"
                     and "/__pycache__/" not in p)  # .pyc files written when the reference was run from source
    extra = sorted(p for p in d - r if not p.startswith(VOLATILE))
    print(f"dist: {len(d)} files, reference: {len(r)} files")
    print(f"MISSING in dist (outside profiles/plugins): {len(missing)}")
    for p in missing[:80]:
        print("  -", p)
    print(f"EXTRA in dist (outside profiles/plugins): {len(extra)}")
    for folder, n in group(extra).most_common(25):
        print(f"  + {folder}: {n}")
    vol = sorted(p for p in r - d if p.startswith(VOLATILE[:2]))
    print(f"(info) files of the reference not in dist under resources/plugins: {len(vol)}")
    for folder, n in group(vol).most_common(15):
        print(f"  ~ {folder}: {n}")


if __name__ == "__main__":
    main()
