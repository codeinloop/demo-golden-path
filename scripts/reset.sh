#!/usr/bin/env bash
# Volta a demo ao estado inicial. Idempotente: rode antes de cada ensaio ou apresentação,
# quantas vezes quiser. Para preparar um ato só (e repetir um ato), use scripts/ato.sh.
#   bash scripts/reset.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

clean_workdir "$ROOT/ato1-sem-golden-path"
clean_workdir "$ROOT/ato2-com-golden-path"
clean_audit
forget_claude "$ROOT/ato1-sem-golden-path"
forget_claude "$ROOT/ato2-com-golden-path"

echo "==> Namespaces do time recriados vazios"
for ns in dev-pagamentos staging-pagamentos prod-pagamentos dev-atendimento; do recreate_ns "$ns"; done

echo "==> Identidades, CRDs e políticas"
apply_platform

echo "==> Tokens novos (2 h)"
bash "$ROOT/scripts/issue-kubeconfigs.sh"

echo
echo "Pronto para o ato 1:  bash scripts/ato.sh 1"
