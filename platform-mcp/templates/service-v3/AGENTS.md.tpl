# AGENTS.md — {{name}}

Serviço criado pelo Golden Path **service-v3** em {{date}}. Dono: **{{owner}}** (time `{{team}}`).

## Como este serviço funciona
- Build: `make build` · Testes: `make test` · Lint: `make lint`
- Deploy: **somente** pela plataforma (`deploy_service` via MCP ou pipeline). Nunca rode `kubectl apply` manualmente.

## Golden Path
- Infraestrutura é consumida da plataforma. Não edite `k8s/` à mão; mudanças de infra passam pelo time de plataforma.
- Banco, fila ou cache: use `request_resource` (MCP) ou `platform request-resource <tipo>`.
- Produção: apenas via PR aprovado por `{{owner}}` + pipeline. Agentes não fazem deploy direto em prod.

## Limites
- Não crie Dockerfile novo: a imagem base é a aprovada pela plataforma.
- Não adicione dependências com licença GPL.
- Segredos só via Secret entregue pela plataforma (nunca `.env` commitado).
- Todo manifest precisa das labels `owner`, `team` e de `resources.limits`.

## Antes de abrir PR
- `make test` verde · CHANGELOG atualizado · label `owner:{{owner}}` nos manifests.
