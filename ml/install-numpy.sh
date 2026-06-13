#!/usr/bin/env bash
# Установка NumPy в общий venv.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

ensure_venv
vpip install --upgrade numpy
"$ML_VENV/bin/python" -c "import numpy; print('numpy', numpy.__version__)"
