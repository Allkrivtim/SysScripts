#!/usr/bin/env bash
# Установка Pandas в общий venv.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

ensure_venv
vpip install --upgrade pandas
"$ML_VENV/bin/python" -c "import pandas; print('pandas', pandas.__version__)"
