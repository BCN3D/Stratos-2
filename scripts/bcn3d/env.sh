# Activa el entorno de desarrollo Linux de Stratos (creado por setup_linux_dev.sh).
# Uso:  source scripts/bcn3d/env.sh [ruta_repo]
# Equivale a `source venv/bin/activate` + `cura_run_environment.sh` del flujo conan.

export STRATOS_DEV="${STRATOS_DEV:-$HOME/stratos-dev}"
if [ -n "${1:-}" ]; then
    export STRATOS_REPO="$1"
else
    export STRATOS_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fi

# shellcheck disable=SC1091
source "$STRATOS_DEV/venv/bin/activate"

_PYLIB="$(dirname "$(readlink -f "$STRATOS_DEV/venv/bin/python")")/../lib"

# Módulos nativos del AppImage oficial Cura 5.7.0 + libpython3.10 (los .so la enlazan)
export LD_LIBRARY_PATH="$STRATOS_DEV/native:$_PYLIB${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# Orden: repo Stratos (paquete cura/), plugins/, Uranium 5.7.0 (UM/), módulos nativos
export PYTHONPATH="$STRATOS_REPO:$STRATOS_REPO/plugins:$STRATOS_DEV/Uranium:$STRATOS_DEV/native${PYTHONPATH:+:$PYTHONPATH}"

_SITE="$(python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
export QML2_IMPORT_PATH="$_SITE/PyQt6/Qt6/qml"
export QT_PLUGIN_PATH="$_SITE/PyQt6/Qt6/plugins"
export QT_QPA_FONTDIR="/usr/share/fonts"
export QT_XKB_CONFIG_ROOT="/usr/share/X11/xkb"
# GNOME moderno (Ubuntu 24.04+/26.04, Wayland): Qt 6.6 aborta con
#   GLib-GIO-ERROR ... xsettings does not contain a key named 'antialiasing'
# Solución: forzar XWayland (xcb) y un tema Qt que no cargue GTK.
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-xcb}"
export QT_QPA_PLATFORMTHEME="${QT_QPA_PLATFORMTHEME:-generic}"

unset _PYLIB _SITE
echo "Stratos dev env activo -> repo: $STRATOS_REPO"
