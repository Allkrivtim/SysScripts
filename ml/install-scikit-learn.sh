#!/usr/bin/env bash
# Установка Scikit-Learn в общий venv (пакет scikit-learn, импорт sklearn).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

ensure_venv
vpip install --upgrade scikit-learn
"$ML_VENV/bin/python" -c "import sklearn; print('scikit-learn', sklearn.__version__)"
