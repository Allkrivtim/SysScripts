#!/usr/bin/env bash
# Установка JupyterLab + Notebook + ipykernel в общий venv.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

ensure_venv
vpip install --upgrade jupyterlab notebook ipykernel ipywidgets

# Регистрируем kernel, чтобы окружение было видно в Jupyter
"$ML_VENV/bin/python" -m ipykernel install --user --name ml --display-name "Python ($PY_VERSION ML)"

log "Jupyter установлен."
log "Запуск (доступ извне): $ML_VENV/bin/jupyter lab --ip=0.0.0.0 --no-browser --port=8888"
warn "Для удалённого доступа задайте пароль/токен и откройте порт 8888 в фаерволе."
