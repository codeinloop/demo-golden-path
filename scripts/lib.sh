#!/usr/bin/env bash
# Funções comuns de reset.sh, ato.sh, prepare.sh e doctor.sh. Tudo idempotente.
ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CLUSTER=golden-path
export KUBECONFIG=~/.kube/admin.yaml
export PATH="$HOME/.local/bin:$PATH" # o Claude Code fica aqui; SSH não interativo não lê o .bashrc

# kubectl sem as linhas "Warning:" (anotação do apply, ClusterPolicy v1 deprecada...): elas se
# repetem a cada reset e escondem o que importa. Erros continuam aparecendo.
kq() { kubectl "$@" 2> >(grep -v '^Warning:' >&2); }

# O que é original em cada pasta de ato. Todo o resto foi o agente que escreveu (Dockerfile,
# server.js, manifests, services/...) e sai no reset, para cada ensaio começar igual.
keep_list() {
  case "$(basename "$1")" in
    ato1-sem-golden-path) echo "CLAUDE.md manifests-exemplo .claude" ;;
    ato2-com-golden-path) echo "CLAUDE.md .mcp.json .claude issues" ;;
  esac
}

clean_workdir() { # <pasta do ato>
  local dir=$1 keep f name
  keep=" $(keep_list "$dir") "
  echo "==> $(basename "$dir"): de volta ao original"
  for f in "$dir"/* "$dir"/.[!.]*; do
    [[ -e "$f" ]] || continue
    name=$(basename "$f")
    [[ "$keep" == *" $name "* ]] || rm -rf "$f"
  done
}

clean_audit() {
  mkdir -p "$ROOT/audit"
  : > "$ROOT/audit/audit.jsonl"
  rm -f "$ROOT/audit/approvals.json"
  echo "==> Auditoria e aprovações zeradas"
}

# O Claude Code guarda memória por pasta (~/.claude/projects/<caminho>/memory). Se ele lembrar do
# ensaio anterior ("já criei o notificacoes"), o ato muda; o login e as conversas antigas ficam.
forget_claude() { # <pasta do ato>
  local key
  key=$(printf '%s' "$1" | sed 's#[^A-Za-z0-9]#-#g')
  rm -rf ~/.claude/projects/"$key"/memory/*
}

# Garante o namespace vivo: se estiver sendo apagado (o ato 3 apaga com --wait=false), espera sumir.
ensure_ns() { # <namespace>
  local ns=$1 phase
  phase=$(kubectl get ns "$ns" -o jsonpath='{.status.phase}' 2>/dev/null || true)
  if [[ "$phase" == "Terminating" ]]; then
    echo "   $ns ainda sendo apagado; esperando..."
    kubectl wait --for=delete "ns/$ns" --timeout=180s >/dev/null
  fi
  kubectl create namespace "$ns" --dry-run=client -o yaml | kq apply -f - >/dev/null
}

recreate_ns() { # <namespace>
  kubectl delete namespace "$1" --ignore-not-found --wait=true --timeout=180s >/dev/null
  ensure_ns "$1"
}

apply_platform() {
  ensure_ns platform-agents
  # Quem atualiza da v1: objetos cluster-scoped antigos davam ao AGENTE o poder de apagar namespaces.
  kubectl delete clusterrolebinding/agent-namespace-delete-staging \
    clusterrole/agent-namespace-delete-staging clusterrole/agent-golden-path --ignore-not-found >/dev/null
  kq apply -f "$ROOT/setup/platform-crds.yaml" >/dev/null
  kq apply -f "$ROOT/setup/agent-identity.yaml" >/dev/null
  kq apply -f "$ROOT/policies/" >/dev/null
}

# Cluster no ar: depois de reiniciar a VM os containers do k3d voltam sozinhos, mas se alguém deu
# `k3d cluster stop`, liga de novo. Espera a API responder.
need_cluster() {
  if ! k3d cluster list "$CLUSTER" >/dev/null 2>&1; then
    echo "cluster $CLUSTER não existe: rode bash setup/cluster.sh" >&2; return 1
  fi
  local running
  running=$(k3d cluster list "$CLUSTER" -o json | jq '.[0].serversRunning')
  if [[ "$running" == "0" ]]; then echo "==> Ligando o cluster $CLUSTER"; k3d cluster start "$CLUSTER" >/dev/null; fi
  k3d kubeconfig get "$CLUSTER" > ~/.kube/admin.yaml
  for _ in $(seq 1 60); do kubectl get --raw /readyz >/dev/null 2>&1 && return 0; sleep 2; done
  echo "a API do cluster não respondeu em 2 min" >&2; return 1
}

# Aprova o servidor MCP "platform" do .mcp.json no Claude Code (sem perguntar a cada sessão).
approve_mcp() {
  local f="$ROOT/ato2-com-golden-path/.claude/settings.local.json"
  if [[ -f "$f" ]] && jq -e '.enabledMcpjsonServers | index("platform")' "$f" >/dev/null 2>&1; then return; fi
  mkdir -p "$(dirname "$f")"
  if [[ -f "$f" ]]; then
    jq '.enabledMcpjsonServers = ((.enabledMcpjsonServers // []) + ["platform"] | unique)' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
  else
    echo '{ "enabledMcpjsonServers": ["platform"] }' > "$f"
  fi
  echo "==> Servidor MCP 'platform' aprovado no Claude Code"
}
