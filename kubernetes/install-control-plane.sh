#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
. "${SCRIPT_DIR}/common.sh"

POD_NETWORK_CIDR="${POD_NETWORK_CIDR:-192.168.0.0/16}"
SERVICE_CIDR="${SERVICE_CIDR:-10.96.0.0/12}"
API_SERVER_ADVERTISE_ADDRESS="${API_SERVER_ADVERTISE_ADDRESS:-}"
CONTROL_PLANE_ENDPOINT="${CONTROL_PLANE_ENDPOINT:-}"
KUBECONFIG_USER="${KUBECONFIG_USER:-${SUDO_USER:-root}}"
CALICO_VERSION="${CALICO_VERSION:-v3.32.1}"
INSTALL_CNI="${INSTALL_CNI:-true}"
JOIN_TOKEN_TTL="${JOIN_TOKEN_TTL:-24h}"

usage() {
    cat <<EOF
Использование:
  sudo [ПЕРЕМЕННАЯ=значение ...] $0

Основные переменные окружения:
  KUBERNETES_MINOR=${KUBERNETES_MINOR}
  POD_NETWORK_CIDR=${POD_NETWORK_CIDR}
  SERVICE_CIDR=${SERVICE_CIDR}
  API_SERVER_ADVERTISE_ADDRESS=<IP этой машины>
  CONTROL_PLANE_ENDPOINT=<DNS/IP балансировщика:6443>  # для будущего HA
  KUBECONFIG_USER=${KUBECONFIG_USER}
  CALICO_VERSION=${CALICO_VERSION}
  INSTALL_CNI=true|false
  JOIN_TOKEN_TTL=${JOIN_TOKEN_TTL}
EOF
}

if (( $# > 0 )); then
    case "$1" in
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "Скрипт принимает настройки через переменные окружения." ;;
    esac
fi

require_supported_host
check_host_resources 2
[[ ${POD_NETWORK_CIDR} =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$ ]] || \
    die "POD_NETWORK_CIDR должен быть IPv4 CIDR, например 192.168.0.0/16."
[[ ${SERVICE_CIDR} =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$ ]] || \
    die "SERVICE_CIDR должен быть IPv4 CIDR, например 10.96.0.0/12."
[[ ${CALICO_VERSION} =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || \
    die "CALICO_VERSION должен иметь вид v3.32.1."
[[ ${INSTALL_CNI} == true || ${INSTALL_CNI} == false ]] || \
    die "INSTALL_CNI должен быть true или false."
getent passwd "${KUBECONFIG_USER}" >/dev/null || \
    die "Пользователь ${KUBECONFIG_USER} не существует."

prepare_kubernetes_host

if [[ ! -s /etc/kubernetes/admin.conf ]]; then
    step "Инициализация control plane"
    init_args=(
        init
        --pod-network-cidr "${POD_NETWORK_CIDR}"
        --service-cidr "${SERVICE_CIDR}"
        --cri-socket "${CRI_SOCKET}"
    )
    [[ -z ${API_SERVER_ADVERTISE_ADDRESS} ]] || \
        init_args+=(--apiserver-advertise-address "${API_SERVER_ADVERTISE_ADDRESS}")
    [[ -z ${CONTROL_PLANE_ENDPOINT} ]] || \
        init_args+=(--control-plane-endpoint "${CONTROL_PLANE_ENDPOINT}")

    kubeadm "${init_args[@]}"
else
    info "Control plane уже инициализирован; kubeadm init пропущен."
fi

step "Настройка kubectl"
target_home="$(getent passwd "${KUBECONFIG_USER}" | cut -d: -f6)"
target_group="$(id -gn "${KUBECONFIG_USER}")"
install -d -m 0700 -o "${KUBECONFIG_USER}" -g "${target_group}" "${target_home}/.kube"
install -m 0600 -o "${KUBECONFIG_USER}" -g "${target_group}" \
    /etc/kubernetes/admin.conf "${target_home}/.kube/config"
export KUBECONFIG=/etc/kubernetes/admin.conf
ok "Kubeconfig установлен для ${KUBECONFIG_USER}."

if [[ ${INSTALL_CNI} == true ]]; then
    step "Установка Calico ${CALICO_VERSION}"
    calico_dir="$(mktemp -d)"
    trap 'rm -rf "${calico_dir}"' EXIT
    calico_base="https://raw.githubusercontent.com/projectcalico/calico/${CALICO_VERSION}/manifests"

    curl -fsSL "${calico_base}/v1_crd_projectcalico_org.yaml" -o "${calico_dir}/calico-crds.yaml"
    curl -fsSL "${calico_base}/tigera-operator.yaml" -o "${calico_dir}/tigera-operator.yaml"
    curl -fsSL "${calico_base}/custom-resources.yaml" -o "${calico_dir}/custom-resources.yaml"
    sed -Ei "s#^([[:space:]]*cidr:[[:space:]]*).+#\\1${POD_NETWORK_CIDR}#" \
        "${calico_dir}/custom-resources.yaml"
    grep -Eq "^[[:space:]]*cidr:[[:space:]]*${POD_NETWORK_CIDR//./\\.}[[:space:]]*$" \
        "${calico_dir}/custom-resources.yaml" || \
        die "Не удалось задать POD_NETWORK_CIDR в манифесте Calico."

    kubectl apply --server-side -f "${calico_dir}/calico-crds.yaml"
    kubectl apply --server-side -f "${calico_dir}/tigera-operator.yaml"
    kubectl wait --for=condition=Established crd/installations.operator.tigera.io --timeout=120s
    kubectl apply --server-side -f "${calico_dir}/custom-resources.yaml"

    if kubectl wait --for=condition=Available deployment/tigera-operator \
        -n tigera-operator --timeout=180s; then
        ok "Tigera Operator запущен."
    else
        warn "Calico ещё запускается. Проверьте: kubectl get tigerastatus"
    fi

    if kubectl wait --for=condition=Ready node --all --timeout=300s; then
        ok "Control-plane-нода перешла в состояние Ready."
    else
        warn "Нода пока не Ready. Проверьте: kubectl get nodes; kubectl get pods -A"
    fi
else
    warn "CNI не установлен (INSTALL_CNI=false). Установите ровно один CNI-плагин вручную."
fi

step "Команда подключения worker-нод"
umask 077
join_command="$(kubeadm token create --ttl "${JOIN_TOKEN_TTL}" --print-join-command)"
printf '%s\n' "${join_command}" > /root/kubeadm-join-command.txt
endpoint="$(awk '{print $3}' <<<"${join_command}")"
token="$(awk '{print $5}' <<<"${join_command}")"
ca_hash="$(awk '{print $7}' <<<"${join_command}")"

echo "${BOLD}На каждой worker-ноде выполните:${RESET}"
printf 'sudo ./install-node.sh %q %q %q\n' "${endpoint}" "${token}" "${ca_hash}"
echo
warn "Join token действует ${JOIN_TOKEN_TTL}; команда также сохранена в /root/kubeadm-join-command.txt (права 600)."
ok "Control plane Kubernetes готов."
