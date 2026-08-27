#!/usr/bin/env bash
set -euo pipefail

#Оформление
RED=$'\e[31m'; GREEN=$'\e[32m'; YELLOW=$'\e[33m'; BLUE=$'\e[34m'; BOLD=$'\e[1m'; RESET=$'\e[0m'

info()  { echo "${BLUE}${BOLD}[*]${RESET} $*"; }
ok()    { echo "${GREEN}${BOLD}[✓]${RESET} $*"; }
warn()  { echo "${YELLOW}${BOLD}[!]${RESET} $*"; }
err()   { echo "${RED}${BOLD}[✗]${RESET} $*" >&2; }
step()  { echo; echo "${BOLD}=== $* ===${RESET}"; }

#Проверки
[[ $EUID -eq 0 ]] || { err "This script need to be run as root."; exit 1; }

host="${1:?usage: $0 <hostname>}"
USERNAME="rootkit"
PUBKEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDXW0h7mTXeJORDDrXeIoPvXh5Mk+ClM1iZjQEbuFX8v feesta009@gmail.com"

echo "${BOLD}Hostname:${RESET} $host"
echo "${BOLD}User:${RESET}     $USERNAME"

# ---------- Таймзона ----------
step "Timezone"
timedatectl set-timezone Europe/Moscow
ok "Europe/Moscow"

# ---------- Хостнейм ----------
step "Hostname"
hostnamectl set-hostname "$host"
ok "hostname: $host"

# ---------- Файервол ----------
step "Firewall"
ufw allow OpenSSH
ufw allow 22/tcp
ufw allow 443
ufw allow 80
ufw --force enable
ok "firewall is set up."

# ---------- Юзер ----------
step "User"
if ! id -u "$USERNAME" &>/dev/null; then
    useradd -m -s /bin/bash "$USERNAME"
    ok "created: $USERNAME"
else
    info "$USERNAME already exist."
fi

# ---------- Sudo без пароля ----------
step "Passwordless sudo"
echo "$USERNAME ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/$USERNAME"
chmod 0440 "/etc/sudoers.d/$USERNAME"
if visudo -cf "/etc/sudoers.d/$USERNAME"; then
    ok "sudoers set up."
else
    err "error in sudoers. deleting file"
    rm -f "/etc/sudoers.d/$USERNAME"
    exit 1
fi

# ---------- Защита от OOM ----------
step "OOM fix"
apt install earlyoom -y
systemctl enable --now earlyoom
mkdir -p /etc/systemd/system/ssh.service.d /etc/systemd/system/sshd.service.d

cat > /etc/systemd/system/ssh.service.d/oom-protect.conf << 'EOF'
[Service]
OOMScoreAdjust=-1000
EOF

cat > /etc/systemd/system/sshd.service.d/oom-protect.conf << 'EOF'
[Service]
OOMScoreAdjust=-1000
EOF
ok "OOM fix set up."

systemctl daemon-reload
systemctl restart ssh 2>/dev/null || systemctl restart sshd

# ---------- SSH-ключи ----------
step "SSH-keys"
install_key() {
    local home="$1" owner="$2"
    install -d -m 700 -o "$owner" -g "$owner" "$home/.ssh"
    touch "$home/.ssh/authorized_keys"
    grep -qxF "$PUBKEY" "$home/.ssh/authorized_keys" || echo "$PUBKEY" >> "$home/.ssh/authorized_keys"
    chmod 600 "$home/.ssh/authorized_keys"
    chown "$owner:$owner" "$home/.ssh/authorized_keys"
    ok "key seted up for $owner"
}
install_key "/home/$USERNAME" "$USERNAME"
install_key "/root" "root"

# ---------- Отключение пароля SSH ----------
step "SSH: password authentification"
sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
systemctl restart ssh 2>/dev/null || systemctl restart sshd
ok "PasswordAuthentication no"

echo
ok "${BOLD}All seted up.${RESET}"
