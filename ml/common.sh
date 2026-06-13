#!/usr/bin/env bash
# Общие функции для ML-скриптов: логирование, определение ОС, работа с venv.
# Подключается остальными скриптами через `source common.sh`. Сам по себе не запускается.

set -euo pipefail

# ---------- Настройки (можно переопределить через переменные окружения) ----------
ML_PREFIX="${ML_PREFIX:-/opt/ml}"          # Корневой каталог окружения
ML_VENV="${ML_VENV:-$ML_PREFIX/venv}"      # Путь до виртуального окружения Python
PY_VERSION="${PY_VERSION:-3.12}"           # Требуемая версия Python
PIP_INDEX_TORCH="${PIP_INDEX_TORCH:-}"     # Можно явно задать index-url для torch (иначе автоопределение)

# ---------- Логирование ----------
log()  { printf '\033[1;32m[+]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; }
die()  { err "$*"; exit 1; }

# ---------- sudo (если запущено не от root) ----------
if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
else
    command -v sudo >/dev/null 2>&1 || die "Нужны права root или установленный sudo"
    SUDO="sudo"
fi

# ---------- Определение ОС ----------
# Выставляет глобальные переменные: OS_ID, OS_VERSION_ID, OS_CODENAME, OS_FAMILY, ARCH
detect_os() {
    [ -n "${OS_FAMILY:-}" ] && return 0   # уже определяли
    [ -r /etc/os-release ] || die "Не найден /etc/os-release — неизвестная ОС"
    # shellcheck disable=SC1091
    . /etc/os-release
    OS_ID="${ID:-unknown}"
    OS_VERSION_ID="${VERSION_ID:-}"
    OS_CODENAME="${VERSION_CODENAME:-}"
    ARCH="$(uname -m)"

    case "$OS_ID" in
        ubuntu|debian|linuxmint|pop) OS_FAMILY="debian" ;;
        rhel|centos|rocky|almalinux|ol|fedora) OS_FAMILY="rhel" ;;
        opensuse*|sles|sled) OS_FAMILY="suse" ;;
        *)
            case "${ID_LIKE:-}" in   # пробуем по ID_LIKE
                *debian*) OS_FAMILY="debian" ;;
                *rhel*|*fedora*|*centos*) OS_FAMILY="rhel" ;;
                *suse*) OS_FAMILY="suse" ;;
                *) OS_FAMILY="unknown" ;;
            esac
            ;;
    esac
    log "ОС: $OS_ID $OS_VERSION_ID (семейство: $OS_FAMILY, арх: $ARCH)"
}

# ---------- Пакетный менеджер (единый интерфейс для apt/dnf/yum/zypper) ----------
pkg_update() {
    detect_os
    case "$OS_FAMILY" in
        debian) $SUDO apt-get update -y ;;
        rhel)   if command -v dnf >/dev/null 2>&1; then $SUDO dnf -y makecache; else $SUDO yum -y makecache; fi ;;
        suse)   $SUDO zypper --non-interactive refresh ;;
        *) die "Неизвестное семейство ОС для обновления пакетов" ;;
    esac
}

pkg_install() {
    detect_os
    case "$OS_FAMILY" in
        debian) DEBIAN_FRONTEND=noninteractive $SUDO apt-get install -y "$@" ;;
        rhel)   if command -v dnf >/dev/null 2>&1; then $SUDO dnf -y install "$@"; else $SUDO yum -y install "$@"; fi ;;
        suse)   $SUDO zypper --non-interactive install -y "$@" ;;
        *) die "Неизвестное семейство ОС для установки пакетов" ;;
    esac
}

# ---------- Python / venv ----------
# Находит интерпретатор нужной версии, печатает его имя в stdout
find_python() {
    if command -v "python$PY_VERSION" >/dev/null 2>&1; then
        echo "python$PY_VERSION"
    elif command -v python3 >/dev/null 2>&1 && \
         python3 -c "import sys; raise SystemExit(0 if '.'.join(map(str,sys.version_info[:2]))=='$PY_VERSION' else 1)"; then
        echo "python3"
    else
        return 1
    fi
}

# Создаёт venv, если его ещё нет
ensure_venv() {
    if [ -x "$ML_VENV/bin/python" ]; then
        return 0
    fi
    local py
    py="$(find_python)" || die "Python $PY_VERSION не найден. Сначала запустите ./install-python.sh"
    log "Создаю виртуальное окружение в $ML_VENV"
    $SUDO mkdir -p "$(dirname "$ML_VENV")"
    $SUDO "$py" -m venv "$ML_VENV"
    # Отдаём каталог текущему пользователю, чтобы pip работал без sudo
    $SUDO chown -R "$(id -u):$(id -g)" "$ML_PREFIX" 2>/dev/null || true
    "$ML_VENV/bin/python" -m pip install --upgrade pip setuptools wheel
}

# Запуск pip из venv
vpip() {
    ensure_venv
    "$ML_VENV/bin/python" -m pip "$@"
}
