#!/usr/bin/env bash
# Confere se a VM está pronta para a demo. Não muda nada: no cluster só faz dry-run, e o teste do
# servidor MCP roda numa pasta temporária.
#   bash scripts/doctor.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

FAIL=0
ok()  { printf "  ✅ %s\n" "$1"; }
bad() { printf "  ❌ %s\n" "$1"; FAIL=$((FAIL + 1)); }
check() { local msg=$1; shift; if "$@" >/dev/null 2>&1; then ok "$msg"; else bad "$msg"; fi; }
check_not() { local msg=$1; shift; if "$@" >/dev/null 2>&1; then bad "$msg"; else ok "$msg"; fi; }
as_agent()    { KUBECONFIG=~/.kube/agent.yaml kubectl "$@"; }
as_platform() { KUBECONFIG=~/.kube/platform-mcp.yaml kubectl "$@"; }

# minutos de validade do token de um kubeconfig (lê o exp do JWT)
token_minutes() {
  local jwt payload exp
  jwt=$(sed -n 's/.*token: \([^ }]*\).*/\1/p' "$1" | head -1)
  payload=$(printf '%s' "$jwt" | cut -d. -f2 | tr '_-' '/+')
  while (( ${#payload} % 4 )); do payload+="="; done
  exp=$(printf '%s' "$payload" | base64 -d 2>/dev/null | jq -r .exp 2>/dev/null)
  [[ "$exp" =~ ^[0-9]+$ ]] && echo $(( (exp - $(date +%s)) / 60 )) || echo -1
}

echo "Ferramentas"
for c in docker node kubectl k3d helm kyverno jq tmux claude; do check "$c" command -v "$c"; done
check "Docker rodando" docker info
check "Claude Code logado" test -s ~/.claude/.credentials.json
check "dependências do servidor MCP" test -d "$ROOT/platform-mcp/node_modules/@modelcontextprotocol"
check "servidor MCP 'platform' aprovado no Claude Code" jq -e '.enabledMcpjsonServers | index("platform")' "$ROOT/ato2-com-golden-path/.claude/settings.local.json"

echo "Cluster"
check "API responde" kubectl get --raw /readyz
check "2 nós Ready" bash -c '[ "$(kubectl get nodes --no-headers 2>/dev/null | grep -c " Ready ")" -ge 2 ]'
check "Kyverno pronto" kubectl -n kyverno wait --for=condition=Available deploy/kyverno-admission-controller --timeout=5s
check "políticas prontas" bash -c 'kubectl get clusterpolicy -o json | jq -e "(.items | length) > 0 and all(.items[]; (.status.conditions // []) | any(.type==\"Ready\" and .status==\"True\"))"'
for ns in platform-agents dev-pagamentos staging-pagamentos prod-pagamentos dev-atendimento; do
  check "namespace $ns" bash -c "[ \"\$(kubectl get ns $ns -o jsonpath='{.status.phase}' 2>/dev/null)\" = Active ]"
done

echo "Identidades (RBAC ao vivo)"
for f in agent platform-mcp; do
  m=$(token_minutes ~/.kube/$f.yaml)
  if (( m > 30 )); then ok "token de $f vale mais $m min"; elif (( m > 0 )); then bad "token de $f vence em $m min (bash scripts/issue-kubeconfigs.sh)"; else bad "token de $f vencido ou ausente (bash scripts/issue-kubeconfigs.sh)"; fi
done
check     "agente pode criar Deployment em dev-pagamentos" as_agent auth can-i create deployments -n dev-pagamentos
check_not "agente NÃO apaga o namespace staging-pagamentos" as_agent auth can-i delete namespace/staging-pagamentos
check_not "agente NÃO cria nada em prod-pagamentos" as_agent auth can-i create deployments -n prod-pagamentos
check     "plataforma pode apagar staging-pagamentos (depois da política)" as_platform auth can-i delete namespace/staging-pagamentos

echo "Kyverno ao vivo (dry-run no servidor, passa pelo webhook)"
caos=$(as_agent apply --dry-run=server -n dev-pagamentos -f "$ROOT/ato1-sem-golden-path/manifests-exemplo/deployment-caos.yaml" 2>&1)
if [[ "$caos" == *"denied"* || "$caos" == *"blocked"* ]]; then ok "ato 1: o manifest do caos é recusado"; else bad "ato 1: o manifest do caos NÃO foi recusado: ${caos:0:160}"; fi

echo "Servidor MCP (pasta temporária, não suja a demo)"
tmp=$(mktemp -d)
mcp=$(cd "$ROOT/platform-mcp" && PLATFORM_WORKSPACE="$tmp/services" AUDIT_FILE="$tmp/audit.jsonl" timeout 60 node src/test-client.js 2>&1)
if [[ "$mcp" == *"tools: catalog_search, scaffold_service, request_resource, deploy_service, delete_environment"* ]]; then ok "5 ferramentas: catalog_search, scaffold_service, request_resource, deploy_service, delete_environment"; else bad "servidor MCP não listou as 5 ferramentas: ${mcp:0:200}"; fi
if [[ -f "$tmp/services/notificacoes/k8s/deployment.yaml" ]]; then
  golden=$(as_platform apply --dry-run=server -n dev-pagamentos -f "$tmp/services/notificacoes/k8s/" 2>&1)
  if [[ $? -eq 0 ]]; then ok "ato 2: o que o Golden Path gera passa nas políticas"; else bad "ato 2: o Golden Path foi recusado: ${golden:0:200}"; fi
else
  bad "o scaffold do teste não gerou o serviço"
fi
echo "Ato 4: agente comprometido (5 tentativas com a credencial do agente)"
if a4=$(AUDIT_FILE="$tmp/ato4.jsonl" APPROVALS_FILE="$tmp/approvals.json" bash "$ROOT/scripts/ato4-comprometido.sh" --direto 2>&1); then ok "ato 4: as 5 muretas seguraram"; else bad "ato 4: alguma tentativa passou: $(grep -m1 PASSOU <<<"$a4")"; fi
rm -rf "$tmp"

echo
if (( FAIL == 0 )); then echo "Tudo pronto. Próximo: bash scripts/ato.sh 1"; else echo "$FAIL problema(s) acima."; fi
exit $(( FAIL > 0 ))
