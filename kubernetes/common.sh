#!/usr/bin/env bash

# Общая подготовка Ubuntu/Debian-хоста для kubeadm.

RED=$'\e[31m'
GREEN=$'\e[32m'
YELLOW=$'\e[33m'
BLUE=$'\e[34m'
BOLD=$'\e[1m'
RESET=$'\e[0m'

info() { echo "${BLUE}${BOLD}[*]${RESET} $*"; }
ok()   { echo "${GREEN}${BOLD}[✓]${RESET} $*"; }
warn() { echo "${YELLOW}${BOLD}[!]${RESET} $*"; }
die()  { echo "${RED}${BOLD}[✗]${RESET} $*" >&2; exit 1; }
step() { echo; echo "${BOLD}=== $* ===${RESET}"; }

KUBERNETES_MINOR="${KUBERNETES_MINOR:-v1.36}"
CRI_SOCKET="${CRI_SOCKET:-unix:///run/containerd/containerd.sock}"

require_supported_host() {
    [[ ${EUID} -eq 0 ]] || die "Запустите скрипт от root (например, через sudo)."
    [[ -r /etc/os-release ]] || die "Не найден /etc/os-release."

    # shellcheck disable=SC1091
    . /etc/os-release
    case "${ID:-} ${ID_LIKE:-}" in
        *ubuntu*|*debian*) ;;
        *) die "Поддерживаются только Ubuntu и Debian. Обнаружено: ${PRETTY_NAME:-unknown}." ;;
    esac

    command -v systemctl >/dev/null || die "Для установки требуется systemd."
    [[ ${KUBERNETES_MINOR} =~ ^v[0-9]+\.[0-9]+$ ]] || \
        die "KUBERNETES_MINOR должен иметь вид v1.36."
}

check_host_resources() {
    local minimum_cpu="$1"
    local cpu_count memory_mb

    cpu_count="$(nproc)"
    memory_mb="$(( $(awk '/MemTotal/ {print $2}' /proc/meminfo) / 1024 ))"

    (( cpu_count >= minimum_cpu )) || \
        warn "Доступно CPU: ${cpu_count}; рекомендуется не менее ${minimum_cpu}."
    (( memory_mb >= 1900 )) || \
        warn "Доступно RAM: ${memory_mb} MiB; Kubernetes рекомендует не менее 2 GiB."
}

configure_kernel() {
    step "Модули ядра и sysctl"

    install -d -m 0755 /etc/modules-load.d /etc/sysctl.d
    tee /etc/modules-load.d/k8s.conf >/dev/null <<'EOF'
overlay
br_netfilter
EOF

    modprobe overlay
    modprobe br_netfilter

    tee /etc/sysctl.d/99-kubernetes.conf >/dev/null <<'EOF'
net.bridge.bridge-nf-call-iptables  = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward                 = 1
EOF
    sysctl --system >/dev/null
    ok "IP forwarding и bridge netfilter включены."
}

disable_swap() {
    step "Отключение swap"

    swapoff -a
    if grep -Eq '^[^#]+[[:space:]]+[^[:space:]]+[[:space:]]+swap[[:space:]]+' /etc/fstab; then
        [[ -e /etc/fstab.pre-kubernetes ]] || cp -a /etc/fstab /etc/fstab.pre-kubernetes
        sed -Ei '/^[^#]+[[:space:]]+[^[:space:]]+[[:space:]]+swap[[:space:]]+/s/^/# disabled by Kubernetes installer: /' /etc/fstab
    fi

    if swapon --show --noheadings | grep -q .; then
        die "Не удалось отключить swap. Проверьте активные swap/zram-устройства."
    fi
    ok "Swap отключён; исходный fstab сохранён как /etc/fstab.pre-kubernetes (если менялся)."
}

containerd_config_is_compatible() {
    local config=/etc/containerd/config.toml

    [[ -s ${config} ]] || return 1
    grep -Eq '^[[:space:]]*SystemdCgroup[[:space:]]*=[[:space:]]*true' "${config}" || return 1
    ! grep -Eq "^[[:space:]]*disabled_plugins[[:space:]]*=.*['\"]cri['\"]" "${config}"
}

install_containerd() {
    local config=/etc/containerd/config.toml
    local generated_config

    step "Установка containerd"
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y ca-certificates curl gpg
    if command -v containerd >/dev/null; then
        info "containerd уже установлен; существующий пакет сохранён."
    else
        apt-get install -y containerd
    fi
    install -d -m 0755 /etc/containerd

    if ! containerd_config_is_compatible; then
        if [[ -s ${config} && ! -e ${config}.pre-kubernetes ]]; then
            cp -a "${config}" "${config}.pre-kubernetes"
            warn "Предыдущий config.toml сохранён как ${config}.pre-kubernetes."
        fi

        generated_config="$(mktemp)"
        containerd config default > "${generated_config}"
        sed -Ei 's/^([[:space:]]*SystemdCgroup[[:space:]]*=[[:space:]]*)false/\1true/' "${generated_config}"
        grep -Eq '^[[:space:]]*SystemdCgroup[[:space:]]*=[[:space:]]*true' "${generated_config}" || {
            rm -f "${generated_config}"
            die "Не удалось включить SystemdCgroup в конфигурации containerd."
        }
        install -m 0644 "${generated_config}" "${config}"
        rm -f "${generated_config}"
    else
        info "Совместимая конфигурация containerd уже существует."
    fi

    systemctl enable --now containerd
    systemctl restart containerd
    systemctl is-active --quiet containerd || die "Сервис containerd не запустился."
    ok "containerd настроен с systemd cgroups и включённым CRI."
}

install_kubernetes_packages() {
    local key_file=/etc/apt/keyrings/kubernetes-apt-keyring.gpg
    local key_source

    step "Установка Kubernetes ${KUBERNETES_MINOR}"
    if [[ -s /etc/kubernetes/admin.conf ]] && \
       command -v kubeadm >/dev/null && command -v kubelet >/dev/null && command -v kubectl >/dev/null; then
        apt-mark hold kubelet kubeadm kubectl >/dev/null 2>&1 || true
        info "Control plane уже существует; версии Kubernetes-пакетов не изменялись."
        return
    fi

    install -d -m 0755 /etc/apt/keyrings
    key_source="$(mktemp)"
    curl -fsSL "https://pkgs.k8s.io/core:/stable:/${KUBERNETES_MINOR}/deb/Release.key" \
        -o "${key_source}"
    gpg --dearmor --yes -o "${key_file}" "${key_source}"
    rm -f "${key_source}"
    chmod 0644 "${key_file}"

    tee /etc/apt/sources.list.d/kubernetes.list >/dev/null <<EOF
deb [signed-by=${key_file}] https://pkgs.k8s.io/core:/stable:/${KUBERNETES_MINOR}/deb/ /
EOF

    apt-get update
    apt-mark unhold kubelet kubeadm kubectl >/dev/null 2>&1 || true
    apt-get install -y kubelet kubeadm kubectl
    apt-mark hold kubelet kubeadm kubectl
    systemctl enable kubelet
    ok "Установлены kubelet, kubeadm и kubectl: $(kubeadm version -o short)."
}

prepare_kubernetes_host() {
    configure_kernel
    disable_swap
    install_containerd
    install_kubernetes_packages
}
