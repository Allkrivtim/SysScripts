#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
. "${SCRIPT_DIR}/common.sh"

CONTROL_PLANE_ENDPOINT="${CONTROL_PLANE_ENDPOINT:-}"
KUBEADM_TOKEN="${KUBEADM_TOKEN:-}"
DISCOVERY_TOKEN_CA_CERT_HASH="${DISCOVERY_TOKEN_CA_CERT_HASH:-}"
NODE_NAME="${NODE_NAME:-}"
PREPARE_ONLY=false

usage() {
    cat <<EOF
Использование:
  sudo $0 --prepare-only
  sudo $0 <CONTROL_PLANE_IP:6443> <TOKEN> <sha256:HASH>
  sudo $0 --control-plane-endpoint <HOST:PORT> --token <TOKEN> \\
    --discovery-token-ca-cert-hash <sha256:HASH> [--node-name <NAME>]

Переменные окружения:
  KUBERNETES_MINOR=${KUBERNETES_MINOR}  CRI_SOCKET=${CRI_SOCKET}
  CONTROL_PLANE_ENDPOINT, KUBEADM_TOKEN, DISCOVERY_TOKEN_CA_CERT_HASH, NODE_NAME
EOF
}

if (( $# >= 3 )) && [[ $1 != --* ]]; then
    CONTROL_PLANE_ENDPOINT="$1"
    KUBEADM_TOKEN="$2"
    DISCOVERY_TOKEN_CA_CERT_HASH="$3"
    shift 3
fi

while (( $# > 0 )); do
    case "$1" in
        --prepare-only)
            PREPARE_ONLY=true
            shift
            ;;
        --control-plane-endpoint)
            (( $# >= 2 )) || die "Для $1 нужно значение."
            CONTROL_PLANE_ENDPOINT="$2"
            shift 2
            ;;
        --token)
            (( $# >= 2 )) || die "Для $1 нужно значение."
            KUBEADM_TOKEN="$2"
            shift 2
            ;;
        --discovery-token-ca-cert-hash)
            (( $# >= 2 )) || die "Для $1 нужно значение."
            DISCOVERY_TOKEN_CA_CERT_HASH="$2"
            shift 2
            ;;
        --node-name)
            (( $# >= 2 )) || die "Для $1 нужно значение."
            NODE_NAME="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            usage >&2
            die "Неизвестный аргумент: $1"
            ;;
    esac
done

require_supported_host
check_host_resources 1

if [[ -s /etc/kubernetes/kubelet.conf ]]; then
    ok "Эта машина уже присоединена к Kubernetes-кластеру."
    exit 0
fi

if [[ ${PREPARE_ONLY} != true ]]; then
    [[ ${CONTROL_PLANE_ENDPOINT} =~ ^[^[:space:]]+:[0-9]+$ ]] || \
        die "Укажите control-plane endpoint в формате HOST:PORT."
    [[ ${KUBEADM_TOKEN} =~ ^[a-z0-9]{6}\.[a-z0-9]{16}$ ]] || \
        die "Некорректный kubeadm token."
    [[ ${DISCOVERY_TOKEN_CA_CERT_HASH} =~ ^sha256:[a-fA-F0-9]{64}$ ]] || \
        die "Некорректный discovery token CA certificate hash."
fi

prepare_kubernetes_host

if [[ ${PREPARE_ONLY} == true ]]; then
    ok "Worker-нода подготовлена. Запустите скрипт ещё раз с параметрами kubeadm join."
    exit 0
fi

step "Присоединение worker-ноды"
join_args=(
    join "${CONTROL_PLANE_ENDPOINT}"
    --token "${KUBEADM_TOKEN}"
    --discovery-token-ca-cert-hash "${DISCOVERY_TOKEN_CA_CERT_HASH}"
    --cri-socket "${CRI_SOCKET}"
)
[[ -z ${NODE_NAME} ]] || join_args+=(--node-name "${NODE_NAME}")

kubeadm "${join_args[@]}"
systemctl is-active --quiet kubelet || die "kubelet не запустился после kubeadm join."

ok "Worker-нода $(hostname) присоединена к ${CONTROL_PLANE_ENDPOINT}."
