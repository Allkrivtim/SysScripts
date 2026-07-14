#!/usr/bin/env bash
set -euo pipefail

#Имя хоста, через флаг.
host="${1:?usage: $0 <hostname>}"

#Дата(оч бесячая хуйня, надо проверить несколько раз)
timedatectl set-timezone Europe/Moscow

#Хостнейм
hostnamectl set-hostname "$host"

#Файервол(nftables)
ufw allow OpenSSH
ufw allow 22/tcp
ufw allow 443
ufw allow 80
ufw --force enable

#Пароль
sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config && sudo systemctl restart sshd
