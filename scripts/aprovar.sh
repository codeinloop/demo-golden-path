#!/usr/bin/env bash
# O OWNER aprova uma ação destrutiva, fora da conversa com o agente (painel da direita no palco).
# O agente não roda isto: quem aprova é uma pessoa. A plataforma confere o ticket neste registro.
#   bash scripts/aprovar.sh OPS-4721 staging pagamentos
# Simulado na demo: o registro é um arquivo. Na vida real é o Jira/ServiceNow/GitLab, com o login do owner.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/platform-mcp" && exec node src/aprovar.js "$@"
