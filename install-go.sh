#!/usr/bin/env bash
set -euo pipefail

GO_VERSION="1.26.4"

echo "Installing Go ${GO_VERSION}..."

# Удаляем старую установку
rm -rf /usr/local/go

# Скачиваем и распаковываем
wget -q "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz"
tar -C /usr/local -xzf "go${GO_VERSION}.linux-amd64.tar.gz"
rm "go${GO_VERSION}.linux-amd64.tar.gz"

# Добавляем PATH, если его еще нет
if ! grep -q '/usr/local/go/bin' ~/.profile 2>/dev/null; then
    echo 'export PATH=$PATH:/usr/local/go/bin' >> ~/.profile
fi

export PATH=$PATH:/usr/local/go/bin

echo
go version
echo "Done. If 'go' is not found in a new terminal, run:"
echo "source ~/.profile"
