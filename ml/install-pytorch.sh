#!/usr/bin/env bash
# Установка PyTorch (torch, torchvision, torchaudio) с автоподбором сборки под версию CUDA.
# Версию CUDA можно навязать через PIP_INDEX_TORCH (напр. https://download.pytorch.org/whl/cu121).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

ensure_venv

# Определяем подходящий index-url PyTorch по версии CUDA. Печатает URL в stdout, логи — в stderr.
detect_torch_index() {
    if [ -n "$PIP_INDEX_TORCH" ]; then
        echo "$PIP_INDEX_TORCH"; return
    fi
    local ver=""
    if command -v nvcc >/dev/null 2>&1; then
        ver="$(nvcc --version | grep -oE 'release [0-9]+\.[0-9]+' | awk '{print $2}')"
    elif command -v nvidia-smi >/dev/null 2>&1; then
        ver="$(nvidia-smi 2>/dev/null | grep -oE 'CUDA Version: [0-9]+\.[0-9]+' | awk '{print $3}')"
    fi
    if [ -z "$ver" ]; then
        warn "GPU/CUDA не обнаружены — ставлю CPU-сборку PyTorch"
        echo "https://download.pytorch.org/whl/cpu"; return
    fi
    log "Обнаружена CUDA $ver" >&2
    local major="${ver%%.*}" minor="${ver#*.}"
    if   [ "$major" -ge 13 ];                          then echo "https://download.pytorch.org/whl/cu128"
    elif [ "$major" -eq 12 ] && [ "$minor" -ge 6 ];    then echo "https://download.pytorch.org/whl/cu126"
    elif [ "$major" -eq 12 ] && [ "$minor" -ge 4 ];    then echo "https://download.pytorch.org/whl/cu124"
    elif [ "$major" -eq 12 ];                          then echo "https://download.pytorch.org/whl/cu121"
    elif [ "$major" -eq 11 ];                          then echo "https://download.pytorch.org/whl/cu118"
    else warn "Неизвестная версия CUDA $ver — пробую cu121"; echo "https://download.pytorch.org/whl/cu121"
    fi
}

INDEX="$(detect_torch_index)"
log "PyTorch будет установлен с индекса: $INDEX"
vpip install --upgrade torch torchvision torchaudio --index-url "$INDEX"

log "Проверка PyTorch:"
"$ML_VENV/bin/python" - <<'PY'
import torch
print("torch:", torch.__version__)
print("CUDA доступна:", torch.cuda.is_available())
if torch.cuda.is_available():
    print("GPU:", torch.cuda.get_device_name(0))
    print("Версия CUDA в сборке:", torch.version.cuda)
PY
