#!/usr/bin/env bash
# Emite kubeconfigs com token curto (2h) para o agente e para o servidor da plataforma.
# Chamado por setup/cluster.sh e scripts/reset.sh. Pode rodar sozinho se o token venceu.
set -euo pipefail
export KUBECONFIG=~/.kube/admin.yaml
SERVER=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')
CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')

issue() { # <service account> <arquivo> <namespace padrão>
  local sa=$1 out=$2 ns=$3
  local token; token=$(kubectl create token "$sa" -n platform-agents --duration=2h)
  cat > "$out" <<EOF
apiVersion: v1
kind: Config
clusters:
- name: golden-path
  cluster: { server: ${SERVER}, certificate-authority-data: ${CA} }
users:
- name: ${sa}
  user: { token: ${token} }
contexts:
- name: ${sa}
  context: { cluster: golden-path, user: ${sa}, namespace: ${ns} }
current-context: ${sa}
EOF
  chmod 600 "$out"
}

mkdir -p ~/.kube
issue agent-claude-code ~/.kube/agent.yaml        dev-pagamentos
issue platform-mcp      ~/.kube/platform-mcp.yaml dev-pagamentos
echo "tokens emitidos (2h): ~/.kube/agent.yaml, ~/.kube/platform-mcp.yaml"
