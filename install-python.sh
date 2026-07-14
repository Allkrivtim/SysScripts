#!/usr/bin/env bash
set -euo pipefail

PYTHON_VERSION="3.12.11"

echo "Installing Python ${PYTHON_VERSION}..."

# Зависимости для сборки
apt update
apt install -y \
    build-essential \
    wget \
    curl \
    ca-certificates \
    libssl-dev \
    zlib1g-dev \
    libbz2-dev \
    libreadline-dev \
    libsqlite3-dev \
    libffi-dev \
    libncursesw5-dev \
    xz-utils \
    tk-dev \
    libxml2-dev \
    libxmlsec1-dev \
    liblzma-dev \
    uuid-dev

# Скачивание
cd /tmp
wget -q "https://www.python.org/ftp/python/${PYTHON_VERSION}/Python-${PYTHON_VERSION}.tgz"

tar -xf "Python-${PYTHON_VERSION}.tgz"
cd "Python-${PYTHON_VERSION}"

# Сборка
./configure \
    --enable-optimizations \
    --with-lto \
    --enable-shared

make -j"$(nproc)"

# Устанавливаем без замены системного python3
make altinstall

# Обновляем кеш библиотек
ldconfig

# Симлинки
ln -sf /usr/local/bin/python3.12 /usr/local/bin/python
ln -sf /usr/local/bin/pip3.12 /usr/local/bin/pip

echo
python --version
python3.12 --version
pip --version

echo "Done."
