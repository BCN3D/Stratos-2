"""Collect the native/binary dependencies of Stratos 2.x (Cura 5.7 base) WITHOUT conan.

The conan 1 remote of UltiMaker no longer exists, so the conan packages that a Stratos build used
(curaengine, pyarcus, pysavitar, pynest2d, dulcificum, curaengine_plugin_gradual_flow, cura_binary_data)
cannot be downloaded anymore. BCN3D never modified them: they are the official UltiMaker 5.7.0 builds.
This script takes exactly those components from the official, signed UltiMaker Cura 5.7.0 Windows
installer (already extracted with 7-Zip) and from the cura-binary-data repository (tag 5.7.0).

Output layout (consumed by make_spec.py):
    <out>/bin/                          CuraEngine.exe, curaengine_plugin_gradual_flow.exe, py*.pyd + the DLLs they need
    <out>/gradualflow/CuraEngineGradualFlow/   plugin (-> share/cura/plugins)
    <out>/gradualflow/bundled_packages/        bundled package json (-> share/cura/resources/bundled_packages)
    <out>/binary_data/cura/resources/   firmware, what's new, compiled translations missing in the repo
    <out>/binary_data/uranium/resources/ compiled Uranium translations
    <out>/binary_data/windows/          USB/Arduino drivers (-> share/windows)

Usage:
    python collect_deps.py --official C:/stratos-build/cura-5.7.0-win --binary-data C:/stratos-build/cura-binary-data
                           --repo <Stratos-2> --uranium C:/stratos-build/Uranium --out C:/stratos-build/deps
"""
import argparse
import shutil
from pathlib import Path

import pefile  # Installed with PyInstaller on Windows.

# Entry points whose DLL dependencies must be bundled (the Python extension modules and the engine).
SEEDS = ["CuraEngine.exe", "curaengine_plugin_gradual_flow.exe", "pyArcus.pyd", "pySavitar.pyd",
         "pynest2d.pyd", "pyDulcificum.cp310-win_amd64.pyd"]
# Provided by our own Python 3.10 / PyInstaller, never taken from the official installer.
SKIP_PREFIXES = ("python3",)


def _imports(path: Path):
    pe = pefile.PE(str(path), fast_load=True)
    pe.parse_data_directories(directories=[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_IMPORT"],
                                           pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT"]])
    names = []
    for attr in ("DIRECTORY_ENTRY_IMPORT", "DIRECTORY_ENTRY_DELAY_IMPORT"):
        for entry in getattr(pe, attr, []):
            names.append(entry.dll.decode())
    pe.close()
    return names


def collect_binaries(official: Path, out_bin: Path):
    available = {p.name.lower(): p for p in official.iterdir() if p.is_file()}
    todo, done = [s.lower() for s in SEEDS], set()
    while todo:
        name = todo.pop()
        if name in done:
            continue
        if name not in available:
            if name in (s.lower() for s in SEEDS):
                raise SystemExit(f"Missing {name} in the official installer")
            continue  # System DLL (kernel32, user32...), not bundled.
        done.add(name)
        for dep in _imports(available[name]):
            dep = dep.lower()
            if not dep.startswith(SKIP_PREFIXES) and dep not in done:
                todo.append(dep)
    # Shipped by the official build too: nest2d.dll (pynest2d) and the Universal CRT forwarders (only
    # needed on old Windows versions, kept so the installation matches the published Stratos builds).
    done.update(n for n in available if n == "nest2d.dll" or n.startswith("api-ms-win-"))
    out_bin.mkdir(parents=True, exist_ok=True)
    for name in sorted(done):
        shutil.copy2(available[name], out_bin / available[name].name)
    return sorted(available[n].name for n in done)


def copy_tree(src: Path, dst: Path):
    if src.exists():
        shutil.copytree(src, dst, dirs_exist_ok=True)


def copy_missing_translations(official_i18n: Path, own_i18n: Path, dst_i18n: Path):
    """Compiled .mo files present in the official build but not in our sources (they are produced by the
    cura_binary_data/uranium conan packages, not by git)."""
    count = 0
    for mo in official_i18n.rglob("*.mo"):
        rel = mo.relative_to(official_i18n)
        if not (own_i18n / rel).exists():
            (dst_i18n / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(mo, dst_i18n / rel)
            count += 1
    return count


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--official", type=Path, required=True)
    ap.add_argument("--binary-data", type=Path, required=True)
    ap.add_argument("--repo", type=Path, required=True)
    ap.add_argument("--uranium", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    a = ap.parse_args()

    if a.out.exists():
        shutil.rmtree(a.out)
    share = a.official / "share"

    bins = collect_binaries(a.official, a.out / "bin")
    print(f"bin: {len(bins)} files: {', '.join(bins)}")

    gf = share / "cura" / "plugins" / "CuraEngineGradualFlow"
    copy_tree(gf, a.out / "gradualflow" / "CuraEngineGradualFlow")
    bp = a.out / "gradualflow" / "bundled_packages"
    bp.mkdir(parents=True, exist_ok=True)
    shutil.copy2(share / "cura" / "resources" / "bundled_packages" / "bundled_CuraEngineGradualFlow.json", bp)

    bd = a.out / "binary_data"
    copy_tree(a.binary_data / "cura" / "resources", bd / "cura" / "resources")
    copy_tree(a.binary_data / "windows", bd / "windows")
    n_cura = copy_missing_translations(share / "cura" / "resources" / "i18n", a.repo / "resources" / "i18n",
                                       bd / "cura" / "resources" / "i18n")
    n_um = copy_missing_translations(share / "uranium" / "resources" / "i18n", a.uranium / "resources" / "i18n",
                                     bd / "uranium" / "resources" / "i18n")
    print(f"translations added: cura {n_cura}, uranium {n_um}")


if __name__ == "__main__":
    main()
