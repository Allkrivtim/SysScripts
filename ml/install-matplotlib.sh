#!/usr/bin/env bash
# Установка Matplotlib в общий venv.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

ensure_venv
vpip install --upgrade matplotlib
"$ML_VENV/bin/python" -c "import matplotlib; print('matplotlib', matplotlib.__version__)"
