#!/usr/bin/env bash
# Prepara un entorno de DESARROLLO Linux para Stratos (base Cura 5.7) SIN conan.
#
# Por qué existe: Stratos 2.x está basado en Cura 5.7 + Conan 1, y el remote Conan 1
# de UltiMaker (cura.jfrog.io / cura-conan-dev) ya no existe. Este script reconstruye
# un entorno equivalente a `conan install ... -g VirtualPythonEnv`:
#   - Python 3.10 (mismo que cpython/3.10.4 de conan) vía uv
#   - requirements*.txt del repo vía pip
#   - Uranium 5.7.0 desde git (código Python puro)
#   - Binarios nativos (CuraEngine, pyArcus, pySavitar, pynest2d, pyDulcificum + libs)
#     extraídos del AppImage OFICIAL de UltiMaker Cura 5.7.0 (sin ejecutarlo: unsquashfs)
#
# Sirve para ejecutar desde código y pasar tests. NO sirve para generar instaladores
# oficiales (eso se hace en las máquinas de build con su entorno conan).
#
# Uso: scripts/bcn3d/setup_linux_dev.sh            (idempotente; destino ~/stratos-dev)
#      STRATOS_DEV=/otra/ruta scripts/bcn3d/setup_linux_dev.sh
# Requisitos del sistema: git, curl, unsquashfs (squashfs-tools), uv (~/.local/bin/uv)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEV="${STRATOS_DEV:-$HOME/stratos-dev}"
CURA_VER="5.7.0"
APPIMAGE="UltiMaker-Cura-${CURA_VER}-linux-X64.AppImage"
UV="$(command -v uv || echo "$HOME/.local/bin/uv")"

echo ">> Repo: $REPO"
echo ">> Entorno: $DEV"
mkdir -p "$DEV/downloads" "$DEV/native"

# 1) Python 3.10 + venv
if [ ! -x "$DEV/venv/bin/python" ]; then
    "$UV" python install 3.10
    "$UV" venv -p 3.10 "$DEV/venv"
fi
PY="$DEV/venv/bin/python"
"$PY" -m pip --version >/dev/null 2>&1 || "$PY" -m ensurepip >/dev/null

# 2) Dependencias Python (uv no parsea bien requirements.txt de Cura -> pip)
"$PY" -m pip install -q -r "$REPO/requirements.txt"
"$PY" -m pip install -q -r "$REPO/requirements-ultimaker.txt"        # libCharon
"$PY" -m pip install -q -r "$REPO/requirements-dev.txt" patchelf    # pytest, pyinstaller 6.3.0...

# 3) Uranium 5.7.0
if [ ! -d "$DEV/Uranium/.git" ]; then
    git clone -q --depth 1 -b "$CURA_VER" https://github.com/Ultimaker/Uranium.git "$DEV/Uranium"
fi

# 4) Binarios nativos desde el AppImage oficial (sin ejecutarlo)
if [ ! -f "$DEV/native/CuraEngine" ]; then
    [ -f "$DEV/downloads/$APPIMAGE" ] || curl -sSL -o "$DEV/downloads/$APPIMAGE" \
        "https://github.com/Ultimaker/Cura/releases/download/${CURA_VER}/${APPIMAGE}"
    # offset del squashfs = fin del runtime ELF (shoff + shentsize*shnum)
    OFF=$(python3 -I -c '
import sys, struct
d = open(sys.argv[1], "rb").read(4096)
shoff = struct.unpack_from("<Q", d, 0x28)[0]
shentsize, shnum = struct.unpack_from("<HH", d, 0x3A)
print(shoff + shentsize * shnum)' "$DEV/downloads/$APPIMAGE")
    rm -rf "$DEV/cura-${CURA_VER}-appimage"
    unsquashfs -q -o "$OFF" -d "$DEV/cura-${CURA_VER}-appimage" "$DEV/downloads/$APPIMAGE" >/dev/null
    A="$DEV/cura-${CURA_VER}-appimage"
    cp -a "$A"/pyArcus.so "$A"/pySavitar.so "$A"/pynest2d.so "$A"/pyDulcificum.cpython-310-x86_64-linux-gnu.so \
          "$A"/libArcus.so "$A"/libSavitar.so "$A"/libnest2d.so "$A"/libdulcificum.so \
          "$A"/libnlopt.so* "$A"/libpolyclipping.so* "$A"/libcuraengine_grpc_definitions.so \
          "$A"/CuraEngine "$A"/curaengine_plugin_gradual_flow "$DEV/native/"
    # El AppImage deja el intérprete ELF como ruta RELATIVA (lib64/ld-linux...): se arregla
    for b in CuraEngine curaengine_plugin_gradual_flow; do
        "$DEV/venv/bin/patchelf" --set-interpreter /lib64/ld-linux-x86-64.so.2 "$DEV/native/$b"
    done
fi
# CuraEngineBackend busca el motor junto a sys.executable
ln -sf "$DEV/native/CuraEngine" "$DEV/venv/bin/CuraEngine"
ln -sf "$DEV/native/curaengine_plugin_gradual_flow" "$DEV/venv/bin/curaengine_plugin_gradual_flow"

# 5) Verificación
# shellcheck disable=SC1091
source "$REPO/scripts/bcn3d/env.sh" "$REPO" >/dev/null
python -c "import pyArcus, pySavitar, pynest2d, pyDulcificum, UM, cura, Charon; print('>> imports OK')"
CuraEngine help 2>&1 | grep -m1 -i "version" || { echo "CuraEngine no arranca"; exit 1; }
echo ">> Listo. Ejecuta: scripts/bcn3d/run_stratos.sh"
