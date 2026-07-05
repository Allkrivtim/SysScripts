#!/usr/bin/env bash
set -euo pipefail

#Получить название ОС(Debian, Ubuntu и т.п).
os="${1:-$(. /etc/os-release && echo "$ID")}"

#Обновление и установка базовых пакетов
apt-get update && apt-get upgrade -y

apt-get install -y curl git nginx micro certbot python3-certbot-nginx htop ncdu tmux zip unzip tree tcpdump mtr ufw fail2ban ca-certificates gnupg

#Установка Docker и Docker-Compose(plugin)
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/$os/gpg \
    -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
  https://download.docker.com/linux/$os \
  $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | tee /etc/apt/sources.list.d/docker.list > /dev/null

apt-get update
apt-get install -y \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

#Автозапуск докера, мб стоит вырубить как с Nginx
systemctl enable --now docker

#Автозапуск Nginx, вырублено по дефолту
#systemctl enable nginx && systemctl start nginx
