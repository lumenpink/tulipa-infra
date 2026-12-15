# Spec #142: Authelia na frente do Gossnab com exceções delimitadas no Caddy do `obizero`

- **Ticket:** #142 (parte de `lumen/gossnab#77`; coordenado com `lumen/gossnab#83` e `#84`)
- **Branch:** `feat/142-ops-caddy-authelia-authelia-na-frente-do-gossnab-com-excec`

## Contexto e Alinhamento de Vhost
O bloco do Gossnab em `obizero/stacks/infra/static/caddy/Caddyfile` opera sob `gossnab.{$DOMAIN:lohn.in}` (usado pelo Forgejo em `FORGEJO__webhook__ALLOWED_HOST_LIST`, pelos testes em `tests/infra/test_obizero_gossnab_stack.sh` e pela regra `*.lohn.in` no Authelia). Mantemos `gossnab.{$DOMAIN:lohn.in}` e substituímos o `reverse_proxy gossnabd:8080` aberto por proteção via `vpn_only`, anti-spoofing de cabeçalhos `Remote-*` e `forward_auth` no Authelia (`aaa:9091`), seguindo o padrão do bloco `mocambo.{$DOMAIN:lohn.in}`.

## Decisões e Alternativas Descartadas
1. **Perímetro de rede (`route { import vpn_only ... }`):**
   - **Escolhido:** Envolver `import vpn_only`, a limpeza de cabeçalhos e os blocos `handle` dentro de um bloco `route { ... }` no topo de `gossnab.{$DOMAIN:lohn.in}` (mantendo `handle_errors` no nível do site). Sem `route`, o Caddy ordena `handle` antes do `respond` de `vpn_only`, o que deixaria `/healthz` e as exceções acessíveis antes da checagem de rede.
   - **Descartado:** Deixar `import vpn_only` fora de `route`, abrir exceções por IP ou deixar sem restrição de rede.
2. **Anti-spoofing de cabeçalhos `Remote-*`:**
   - **Escolhido:** Remover explicitamente `Remote-User`, `Remote-Groups`, `Remote-Name` e `Remote-Email` da requisição do cliente com `request_header -Remote-*` no topo do bloco, antes de qualquer `handle` ou `forward_auth`.
   - **Descartado:** Confiar apenas na sobrescrita do `copy_headers` dentro do `forward_auth`, pois as rotas que dão bypass no Authelia (`/healthz`, webhooks, `Bearer goss_svc_*`) não passam pelo `forward_auth` e repassariam cabeçalhos forjados pelo cliente ao `gossnabd`.
3. **Exceções delimitadas e prefixo de token `goss_svc_*`:**
   - **Escolhido:** Declarar matchers e blocos `handle` explícitos antes do fluxo padrão `handle` com `forward_auth`:
     - `GET /healthz` (`@healthz`: `method GET`, `path /healthz`) para probes do Esporo.
     - `POST /api/v1/webhooks/*` (`@webhooks`: `method POST`, `path /api/v1/webhooks/*`) para webhooks da forja (validados por segredo próprio no Gossnab).
     - Leituras de serviço com Bearer (`@service_read`: `method GET HEAD`, `path /api/v1/*`, `header Authorization "Bearer goss_svc_*"`).
     - Evento de deploy do Kombinat (`@kombinat_deploy`: `method POST`, `path /api/v1/events/deployment`, `header Authorization "Bearer goss_svc_*"`).
   - **Descartado:** Usar `Bearer *` genérico ou liberar `/api/v1/*` inteiro sem autenticação. O prefixo `goss_svc_*` segue a convenção `moca_svc_*` do Mocambo (`#115`) e precisa estar alinhado com os tokens emitidos pelo `lumen/gossnab#84` e pelo Kombinat.
4. **Tratamento de `401` (`handle_errors`):**
   - **Escolhido:** Redirecionar `401` para `https://auth.{labels.1}.{labels.0}/?rd={scheme}://{host}{uri}` apenas quando `not header Authorization *`, evitando redirecionamento HTML para chamadas de API.
   - **Descartado:** Reutilizar `import authelia_auth` diretamente sem isolamento, pois o redirecionamento incondicional em `401` e a ausência de `handle` exclusivo para as exceções quebrariam o contrato de API/webhooks.

## Critérios de Aceitação e Nota de Deploy
- O bloco `gossnab.{$DOMAIN:lohn.in}` em `obizero/stacks/infra/static/caddy/Caddyfile` passa em `caddy adapt`, em `tests/infra/test_obizero_gossnab_stack.sh` e em `tests/infra/test_obizero_gossnab_caddy.sh` (incluindo mutações de anti-spoofing, ordem dos `handle` e restrição `goss_svc_*`).
- A validação efetiva dos tokens `goss_svc_*` e dos cabeçalhos `Remote-*` pelo backend depende da imagem do `gossnabd` com `lumen/gossnab#83` e `#84` em execução.
