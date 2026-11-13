#!/usr/bin/env bash
# Deixa a máquina pronta para a demo: ferramentas, cluster, Kyverno, políticas, identidades,
# aprovação do MCP no Claude Code, reset e conferência. Idempotente: rode quantas vezes quiser.
#   bash scripts/prepare.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

bash setup/install.sh
bash setup/cluster.sh
# shellcheck source=lib.sh
source scripts/lib.sh
approve_mcp
bash scripts/reset.sh
echo
bash scripts/doctor.sh
