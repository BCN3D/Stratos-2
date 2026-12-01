#!/usr/bin/env bash
# Arranca Stratos desde el código fuente (Linux). Argumentos extra se pasan a cura_app.py
# (p.ej. --debug, --external-backend, un fichero .stl/.3mf).
# Logs: ~/.local/share/BCN3D Stratos/<major.minor>/stratos.log  (y stdout de este proceso)
set -eo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "$REPO/scripts/bcn3d/env.sh" "$REPO"
cd "$REPO"
exec python cura_app.py "$@"
