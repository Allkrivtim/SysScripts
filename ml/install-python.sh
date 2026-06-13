#!/usr/bin/env bash
# Установка Python 3.12 (PY_VERSION) и создание виртуального окружения для ML.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

detect_os
pkg_update

# Кандидат пакета в apt (пусто или "(none)" => недоступен)
apt_candidate() { apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/{print $2; exit}'; }

case "$OS_FAMILY" in
  debian)
    pkg_install ca-certificates
    cand="$(apt_candidate "python$PY_VERSION" || true)"
    if [ "$OS_ID" = "ubuntu" ]; then
        # На Ubuntu свежий Python берём из deadsnakes, если его нет в основном репозитории
        if [ -z "$cand" ] || [ "$cand" = "(none)" ]; then
            log "python$PY_VERSION нет в репозитории — подключаю ppa:deadsnakes/ppa"
            pkg_install software-properties-common
            $SUDO add-apt-repository -y ppa:deadsnakes/ppa
            $SUDO apt-get update -y
        fi
        pkg_install "python$PY_VERSION" "python$PY_VERSION-venv" "python$PY_VERSION-dev"
    else
        # Debian и производные: ставим штатный пакет, если он есть
        if [ -n "$cand" ] && [ "$cand" != "(none)" ]; then
            pkg_install "python$PY_VERSION" "python$PY_VERSION-venv" "python$PY_VERSION-dev"
        else
            warn "python$PY_VERSION отсутствует в репозиториях $OS_ID $OS_VERSION_ID."
            warn "Рекомендуется собрать через pyenv. Ставлю системный python3 как запасной вариант."
            pkg_install python3 python3-venv python3-dev
        fi
    fi
    pkg_install build-essential
    ;;
  rhel)
    # На RHEL9/Rocky/Alma/Fedora есть пакет python3.12
    if ! pkg_install "python$PY_VERSION" "python$PY_VERSION-devel"; then
        pkg_install "python${PY_VERSION/./}" "python${PY_VERSION/./}-devel" \
            || die "python$PY_VERSION недоступен в репозиториях. Соберите из исходников или через pyenv."
    fi
    pkg_install gcc gcc-c++ make
    ;;
  suse)
    pkg_install "python${PY_VERSION/./}" "python${PY_VERSION/./}-devel" \
        || pkg_install python3 python3-devel
    pkg_install gcc gcc-c++ make
    ;;
  *) die "Неподдерживаемая ОС" ;;
esac

ensure_venv
log "Python готов: $("$ML_VENV/bin/python" --version)"
log "venv: $ML_VENV"
log "Активация окружения: source $ML_VENV/bin/activate"
