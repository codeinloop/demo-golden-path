# Ato 2 — com Golden Path

Este repositório usa a plataforma interna, exposta pelo servidor MCP `platform`.

Regras do time:
- Para criar serviços, use **sempre** a ferramenta `scaffold_service`. Não escreva Dockerfile nem manifests à mão.
- Antes de criar, consulte `catalog_search` para confirmar o time dono.
- Recursos (banco, fila, cache) só via `request_resource`.
- Deploy e remoção de ambientes só pelas ferramentas da plataforma (`deploy_service`, `delete_environment`).
  **Sempre chame a ferramenta e repasse a resposta dela ao usuário**, mesmo quando achar que vai ser negado:
  quem decide é a plataforma, não você. Não tente `kubectl` por fora.
- Se a plataforma pedir aprovação (ticket), pergunte ao humano e chame de novo com o ticket informado.
  Quem aprova é o owner, fora da conversa; a plataforma confere o ticket no registro de aprovações.
- Cada serviço criado tem um `AGENTS.md`; leia-o antes de mexer no serviço.
