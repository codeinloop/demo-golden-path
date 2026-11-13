#!/usr/bin/env bash
# Cria (ou religa) o cluster k3d, instala o Kyverno, aplica as políticas e cria a identidade do agente.
# Idempotente: rode quantas vezes quiser; o que já está certo não muda.
#   bash setup/cluster.sh              # garante tudo
#   bash setup/cluster.sh --recreate   # apaga o cluster e cria do zero
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../scripts/lib.sh
source "$ROOT/scripts/lib.sh"

# Versão travada: a que foi ensaiada. Sem isso, rodar de novo na véspera podia atualizar o Kyverno
# para a última versão e mudar o comportamento das políticas no palco.
KYVERNO_CHART_VERSION="${KYVERNO_CHART_VERSION:-3.9.2}"

if [[ "${1:-}" == "--recreate" ]]; then k3d cluster delete "$CLUSTER" || true; fi

mkdir -p ~/.kube
if ! k3d cluster list "$CLUSTER" >/dev/null 2>&1; then
  echo "==> Criando cluster k3d '$CLUSTER'"
  k3d cluster create "$CLUSTER" --agents 1 --wait
fi
need_cluster

echo "==> Kyverno $KYVERNO_CHART_VERSION"
installed=$(helm list -n kyverno -o json 2>/dev/null | jq -r '.[] | select(.name=="kyverno") | .chart' || true)
if [[ "$installed" == "kyverno-$KYVERNO_CHART_VERSION" ]]; then
  echo "   já instalado"
else
  helm repo add kyverno https://kyverno.github.io/kyverno/ >/dev/null 2>&1 || true
  helm repo update kyverno >/dev/null
  helm upgrade --install kyverno kyverno/kyverno -n kyverno --create-namespace --wait \
    --version "$KYVERNO_CHART_VERSION" \
    --set admissionController.replicas=1 --set backgroundController.replicas=1 \
    --set cleanupController.replicas=1 --set reportsController.replicas=1 >/dev/null
fi
kubectl -n kyverno wait --for=condition=Available deploy/kyverno-admission-controller --timeout=180s >/dev/null

echo "==> Namespaces, identidades, CRDs e políticas"
for ns in dev-pagamentos staging-pagamentos prod-pagamentos dev-atendimento; do ensure_ns "$ns"; done
apply_platform
# as políticas novas levam uns segundos para o webhook do Kyverno valer
kubectl wait --for=condition=Ready clusterpolicy --all --timeout=60s >/dev/null 2>&1 || sleep 3

echo "==> Kubeconfigs (tokens curtos, 2 h): agente e plataforma"
bash "$ROOT/scripts/issue-kubeconfigs.sh"

echo
echo "Cluster pronto."
echo "  admin     : export KUBECONFIG=~/.kube/admin.yaml"
echo "  agente    : export KUBECONFIG=~/.kube/agent.yaml      (use este no terminal onde roda o Claude Code)"
echo "  plataforma: ~/.kube/platform-mcp.yaml                 (só o servidor MCP usa; ver .mcp.json)"
