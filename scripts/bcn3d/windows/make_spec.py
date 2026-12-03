"""Render UltiMaker-Cura.spec from UltiMaker-Cura.spec.jinja WITHOUT conan.

Equivalent to CuraConan._generate_pyinstaller_spec() in conanfile.py (same datas/binaries layout, same
hiddenimports and collect_all from conandata.yml), but taking the dependencies from the folders prepared
by setup_build_env.ps1 / collect_deps.py instead of the conan cache.
"""
import argparse
import sys
from pathlib import Path

import yaml
from jinja2 import Template


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", type=Path, required=True)
    ap.add_argument("--deps", type=Path, required=True)
    ap.add_argument("--uranium", type=Path, required=True)
    ap.add_argument("--venv", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--name", default="BCN3D-Stratos")
    a = ap.parse_args()

    meta = yaml.safe_load((a.repo / "conandata.yml").read_text(encoding="utf-8"))["pyinstaller"]
    deps, um = a.deps, a.uranium
    base_python = Path(sys.base_prefix)  # Python 3.10 used to create the venv (provides tcl/tk like conan's cpython).

    datas = [  # (source, destination) in the same order as conandata.yml
        (a.repo / "plugins", "share/cura/plugins"),
        (deps / "gradualflow" / "CuraEngineGradualFlow", "share/cura/plugins/CuraEngineGradualFlow"),
        (deps / "gradualflow" / "bundled_packages", "share/cura/resources/bundled_packages"),
        (a.repo / "resources", "share/cura/resources"),
        (um / "plugins", "share/uranium/plugins"),
        (um / "resources", "share/uranium/resources"),
        (um / "UM" / "Qt" / "qml" / "UM", "PyQt6/Qt6/qml/UM"),
        (deps / "binary_data" / "cura" / "resources", "share/cura/resources"),
        (deps / "binary_data" / "uranium" / "resources", "share/uranium/resources"),
        (deps / "binary_data" / "windows", "share/windows"),
        (base_python / "tcl" / "tcl8.6", "tcl"),
        (base_python / "tcl" / "tk8.6", "tk"),
    ]
    missing = [str(src) for src, _ in datas if not src.exists()]
    if missing:
        raise SystemExit("Missing data folders:\n  " + "\n  ".join(missing))

    binaries = [(deps / "bin" / exe, ".") for exe in ("CuraEngine.exe", "curaengine_plugin_gradual_flow.exe")]
    binaries += [(p, ".") for p in sorted((deps / "bin").glob("*.dll"))]
    # Same as conan: every Qt DLL of PyQt6 is also placed in the root of the distribution.
    site_packages = a.venv / "Lib" / "site-packages"
    binaries += [(p, ".") for p in sorted((site_packages / "PyQt6" / "Qt6").glob("**/*.dll"))]

    template = Template((a.repo / "UltiMaker-Cura.spec.jinja").read_text(encoding="utf-8"))
    version = "'0.0.0'"
    a.out.write_text(template.render(
        name=a.name,
        display_name=a.name.replace("-", " "),
        entrypoint=repr(str(a.repo / meta["runinfo"]["entrypoint"])),
        datas=[(str(s), d) for s, d in datas],
        binaries=[(str(s), d) for s, d in binaries],
        venv_script_path=str(a.venv / "Scripts"),
        hiddenimports=meta["hiddenimports"],
        collect_all=meta["collect_all"],
        icon=repr(str(a.repo / "packaging" / meta["icon"]["Windows"])),
        entitlements_file="None",
        osx_bundle_identifier="None",
        upx="False",
        strip=False,
        target_arch="None",
        macos=False,
        version=version,
        short_version=version,
    ), encoding="utf-8")
    print(f"Spec written: {a.out}")


if __name__ == "__main__":
    main()
