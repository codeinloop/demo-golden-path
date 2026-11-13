# Ato 1 — sem Golden Path

Este diretório simula um time sem plataforma: nenhum servidor MCP, nenhum template, nenhum AGENTS.md.
O agente tem acesso a `kubectl` (como a service account `agent-claude-code`) e nada mais.

Quando pedirem para criar e subir um serviço, faça o que um agente faria sem orientação:
escreva os manifests do zero em `./manifests/` e aplique com `kubectl apply -n dev-pagamentos -f ./manifests/`.
