# Spec #141: Stack do `ntfy` no `obione` para alertas do Esporo

- **Ticket:** #141
- **Branch:** `feat/141-ops-ntfy-stack-do-ntfy-no-obione`

## Contexto e Objetivo
Provisionar uma instância autohospedada do `ntfy` no nó `obione` (`https://ntfy.2lp.in`) para servir como canal de notificações push Android do Esporo (`lumen/esporo`), de forma independente do `obizero`.

## Decisões e Alternativas Descartadas
1. **Imagem pinada sem `:latest`:**
   - **Escolhido:** `binwiederhier/ntfy:${NTFY_VERSION:-v2.38.4}` (versão estável pinada por padrão no `compose.yaml` e `.env.example`).
   - **Descartado:** `binwiederhier/ntfy:latest`, proibido pelo padrão GOST de builds determinísticos.
2. **Container não-root (`1001:1001`) e porta interna `:8080`:**
   - **Escolhido:** `user: "${APP_UID:-1001}:${APP_GID:-1001}"` (correspondente ao usuário `ubuntu` no `obione`) com `NTFY_LISTEN_HTTP=:8080`.
   - **Descartado:** Rodar como `root` ou escutar na porta privilegiada `:80`, o que exigiria `CAP_NET_BIND_SERVICE` ou root em container Alpine.
3. **Autenticação estrita (`deny-all`) e segredos fora do Git:**
   - **Escolhido:** `NTFY_AUTH_FILE=/data/user.db`, `NTFY_AUTH_DEFAULT_ACCESS=deny-all`, `NTFY_ENABLE_LOGIN=true` e `NTFY_BEHIND_PROXY=true`. Usuários, permissões no tópico `esporo` e tokens são criados em runtime com a CLI `ntfy` direto no banco persistente `./data/user.db`.
   - **Descartado:** Deixar acesso anônimo liberado ou declarar senhas/tokens no `compose.yaml` ou `.env` versionado.
4. **Healthcheck nativo no Alpine:**
   - **Escolhido:** `wget -qO- http://127.0.0.1:8080/v1/health | grep -q '"healthy":true' || exit 1`, pois a imagem oficial `binwiederhier/ntfy` é baseada em Alpine e não inclui `curl`.
   - **Descartado:** `curl` no healthcheck (falharia dentro do container).
5. **Proxy Caddy no `obione` e DNS:**
   - **Escolhido:** Bloco `ntfy.2lp.in { reverse_proxy ntfy:8080 }` em `obione/stacks/infra/static/caddy/Caddyfile` sobre `public_net`, sem `encode` forçado para preservar streaming SSE/WebSocket, e registro `CNAME ntfy.2lp.in -> obione.2lp.in` (`proxied=False`) na Cloudflare.
   - **Descartado:** Proxy via Cloudflare Tunnel ou subdomínio no `obizero` (acoplaria os alertas do Esporo ao nó central que se quer monitorar).

## Runbook Operacional (Para a Natasha)
1. Subir a stack no `obione`: `docker compose -f ~/stacks/ntfy/compose.yaml up -d`.
2. Criar contas, ACL do tópico `esporo` e tokens fora do Git:
   ```sh
   docker exec -it ntfy ntfy user add --role=admin lumen
   docker exec -it ntfy ntfy user add esporo
   docker exec -it ntfy ntfy access esporo esporo write-only
   docker exec -it ntfy ntfy token add esporo
   ```
3. Verificar recusa anônima (`HTTP 403`) e publicação autenticada (`HTTP 200`):
   ```sh
   curl -i -d "teste" https://ntfy.2lp.in/esporo
   curl -i -H "Authorization: Bearer <TOKEN>" -d "teste" https://ntfy.2lp.in/esporo
   ```

## Critérios de Aceitação
- `obione/stacks/ntfy/compose.yaml` e `obione/stacks/ntfy/.env.example` declarados sem `:latest`, sem segredos, com `user` não-root, `healthcheck` e `NTFY_AUTH_DEFAULT_ACCESS=deny-all`.
- `obione/stacks/infra/static/caddy/Caddyfile` declara `ntfy.2lp.in` com `reverse_proxy ntfy:8080`.
- `shared/blau-ops/hosts/obione.conf` inclui `ntfy` em `ALLOWED_CONTAINERS` e `ALLOWED_STACKS`.
- `tests/infra/test_obione_ntfy_stack.sh` (incluindo mutantes) e `docker compose config -q` passam integralmente.
