#!/usr/bin/env bash
# Полная установка ML-окружения: все компоненты по очереди.
#   SKIP_CUDA=1  пропустить установку драйвера/CUDA (например, если уже стоит)
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

SKIP_CUDA="${SKIP_CUDA:-0}"

run() { log "=== $1 ==="; bash "$SCRIPT_DIR/$1"; }

if [ "$SKIP_CUDA" = "1" ]; then
    warn "Пропускаю установку CUDA (SKIP_CUDA=1)"
else
    run install-cuda.sh
fi

run install-python.sh
run install-pytorch.sh
run install-jupyter.sh
run install-numpy.sh
run install-pandas.sh
run install-scikit-learn.sh
run install-matplotlib.sh

log "Готово! Окружение: $ML_VENV"
log "Активация: source $ML_VENV/bin/activate"
warn "Если ставился драйвер NVIDIA — перезагрузите сервер, затем проверьте nvidia-smi."
