#!/usr/bin/env bash
# Установка драйвера NVIDIA + CUDA Toolkit из официального сетевого репозитория NVIDIA.
# Поддерживаются: Debian/Ubuntu, RHEL/Rocky/Alma/CentOS/Fedora; best-effort для openSUSE/SLES.
#
# Переменные:
#   CUDA_TOOLKIT_PKG  пакет тулкита (по умолчанию cuda-toolkit = последний; можно cuda-toolkit-12-6)
#   INSTALL_DRIVER    1 — ставить и драйвер (по умолчанию), 0 — только toolkit
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

CUDA_TOOLKIT_PKG="${CUDA_TOOLKIT_PKG:-cuda-toolkit}"
INSTALL_DRIVER="${INSTALL_DRIVER:-1}"

detect_os

# Архитектура в терминах репозиториев NVIDIA
case "$ARCH" in
    x86_64)  REPO_ARCH="x86_64" ;;
    aarch64) REPO_ARCH="sbsa" ;;
    *) die "Неподдерживаемая архитектура для CUDA: $ARCH" ;;
esac

# Если драйвер уже стоит — просто сообщим
if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
    log "Драйвер NVIDIA уже установлен:"
    nvidia-smi --query-gpu=name,driver_version --format=csv,noheader || true
fi

case "$OS_FAMILY" in
  debian)
    # ubuntu2204 / ubuntu2404 / debian12 ...
    distro="${OS_ID}$(echo "$OS_VERSION_ID" | tr -d '.')"
    base="https://developer.download.nvidia.com/compute/cuda/repos/${distro}/${REPO_ARCH}"
    pkg_install ca-certificates curl gnupg
    tmpdeb="$(mktemp --suffix=.deb)"
    log "Скачиваю cuda-keyring из $base"
    curl -fsSL "$base/cuda-keyring_1.1-1_all.deb" -o "$tmpdeb" \
        || die "Не удалось скачать cuda-keyring для '$distro'. Проверьте поддержку дистрибутива на developer.download.nvidia.com/compute/cuda/repos"
    $SUDO dpkg -i "$tmpdeb"
    rm -f "$tmpdeb"
    $SUDO apt-get update -y
    pkgs=("$CUDA_TOOLKIT_PKG")
    if [ "$INSTALL_DRIVER" = "1" ]; then pkgs+=(cuda-drivers); fi
    DEBIAN_FRONTEND=noninteractive $SUDO apt-get install -y "${pkgs[@]}"
    ;;
  rhel)
    if [ "$OS_ID" = "fedora" ]; then
        distro="fedora${OS_VERSION_ID}"
    else
        distro="rhel${OS_VERSION_ID%%.*}"   # rhel8 / rhel9
    fi
    base="https://developer.download.nvidia.com/compute/cuda/repos/${distro}/${REPO_ARCH}"
    pkg_install dnf-plugins-core
    $SUDO dnf config-manager --add-repo "$base/cuda-${distro}.repo" \
        || die "Не удалось добавить репозиторий CUDA для '$distro'"
    $SUDO dnf clean all
    if [ "$INSTALL_DRIVER" = "1" ]; then
        # Зависимости для сборки модуля ядра (dkms)
        pkg_install epel-release || true
        pkg_install kernel-devel kernel-headers gcc make dkms || warn "Не все зависимости драйвера поставились"
        $SUDO dnf -y install cuda-drivers || warn "cuda-drivers не установился — поставьте драйвер вручную"
    fi
    $SUDO dnf -y install "$CUDA_TOOLKIT_PKG"
    ;;
  suse)
    distro="sles${OS_VERSION_ID%%.*}"
    base="https://developer.download.nvidia.com/compute/cuda/repos/${distro}/${REPO_ARCH}"
    $SUDO zypper --non-interactive ar -f "$base/cuda-${distro}.repo" cuda || true
    $SUDO zypper --non-interactive refresh
    if [ "$INSTALL_DRIVER" = "1" ]; then
        $SUDO zypper --non-interactive install -y cuda-drivers || warn "cuda-drivers не установился"
    fi
    $SUDO zypper --non-interactive install -y "$CUDA_TOOLKIT_PKG"
    ;;
  *) die "Неподдерживаемая ОС для автоматической установки CUDA" ;;
esac

# Системные переменные окружения для CUDA
profile="/etc/profile.d/cuda.sh"
log "Прописываю PATH/LD_LIBRARY_PATH для CUDA в $profile"
$SUDO tee "$profile" >/dev/null <<'EOF'
# CUDA
if [ -d /usr/local/cuda ]; then
    export PATH="/usr/local/cuda/bin:$PATH"
    export LD_LIBRARY_PATH="/usr/local/cuda/lib64:${LD_LIBRARY_PATH:-}"
fi
EOF

log "CUDA Toolkit установлен."
if [ "$INSTALL_DRIVER" = "1" ]; then
    warn "Драйвер NVIDIA требует ПЕРЕЗАГРУЗКИ сервера для применения."
    warn "Если включён Secure Boot — модуль ядра нужно будет подписать (MOK enrollment)."
fi
log "После перезагрузки/повторного входа проверьте: nvcc --version && nvidia-smi"
