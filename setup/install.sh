#!/usr/bin/env bash
# Instala tudo na VM (Ubuntu 22.04/24.04, amd64). Rode como usuário com sudo.
# Idempotente: o que já está instalado é pulado (o scripts/prepare.sh chama este sempre).
#   bash setup/install.sh
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH" # o Claude Code fica aqui; SSH não interativo não lê o .bashrc

PKGS="curl git ca-certificates jq make tmux"
if ! dpkg -s $PKGS >/dev/null 2>&1; then
  echo "==> Pacotes base"
  sudo apt-get update -qq
  sudo apt-get install -y -qq $PKGS >/dev/null
fi

if ! command -v docker >/dev/null; then
  echo "==> Docker"
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER"
  echo "   (faça logout/login ou 'newgrp docker' depois do script)"
fi

if ! command -v node >/dev/null || [[ "$(node -v | cut -c2-3)" -lt 20 ]]; then
  echo "==> Node.js 22"
  curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash - >/dev/null
  sudo apt-get install -y -qq nodejs >/dev/null
fi

if ! command -v kubectl >/dev/null; then
  echo "==> kubectl"
  KV=$(curl -L -s https://dl.k8s.io/release/stable.txt)
  curl -fsSLo kubectl "https://dl.k8s.io/release/${KV}/bin/linux/amd64/kubectl"
  sudo install -m 0755 kubectl /usr/local/bin/kubectl && rm kubectl
fi

if ! command -v k3d >/dev/null; then
  echo "==> k3d"
  curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
fi

if ! command -v helm >/dev/null; then
  echo "==> helm"
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash >/dev/null
fi

if ! command -v kyverno >/dev/null; then
  echo "==> kyverno CLI"
  KYV=$(curl -s https://api.github.com/repos/kyverno/kyverno/releases/latest | jq -r .tag_name)
  curl -fsSL "https://github.com/kyverno/kyverno/releases/download/${KYV}/kyverno-cli_${KYV}_linux_x86_64.tar.gz" | tar xz kyverno
  sudo install -m 0755 kyverno /usr/local/bin/kyverno && rm kyverno
fi

if ! command -v claude >/dev/null; then
  echo "==> Claude Code"
  curl -fsSL https://claude.ai/install.sh | bash
  echo "   depois: 'claude' uma vez para fazer login"
fi

echo "==> Dependências do servidor MCP"
(cd "$(dirname "$0")/../platform-mcp" && npm install --silent --no-audit --no-fund)

echo "==> Ferramentas prontas"
