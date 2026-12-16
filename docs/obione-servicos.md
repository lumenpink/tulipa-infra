# Serviços no `obione` (`ntfy`)

Documento permanente consolidado a partir do ticket #141.

## 1. Stack `ntfy` para Alertas do Esporo (`https://ntfy.2lp.in`)

Instância autohospedada do `ntfy` no nó `obione` (`obione/stacks/ntfy/`), independente do `obizero`, usada como canal de notificações push Android do Esporo (`lumen/esporo`).

### 1.1 Decisões e Alternativas Descartadas
1. **Imagem pinada sem `:latest`:** `binwiederhier/ntfy:${NTFY_VERSION:-v2.38.4}` (padrão GOST de builds determinísticos).
2. **Container não-root (`1001:1001`) e porta interna `:8080`:** `user: "${APP_UID:-1001}:${APP_GID:-1001}"` (usuário `ubuntu` no `obione`) com `NTFY_LISTEN_HTTP=:8080`. Evita `root` e `CAP_NET_BIND_SERVICE`.
3. **Autenticação estrita (`deny-all`) e segredos fora do Git:** `NTFY_AUTH_FILE=/data/user.db`, `NTFY_AUTH_DEFAULT_ACCESS=deny-all`, `NTFY_ENABLE_LOGIN=true`, `NTFY_BEHIND_PROXY=true`. Usuários, ACLs do tópico `esporo` e tokens são criados em runtime via CLI `ntfy` no banco `./data/user.db`.
4. **Healthcheck nativo no Alpine:** `wget -qO- http://127.0.0.1:8080/v1/health | grep -q '"healthy":true' || exit 1` (imagem não inclui `curl`).
5. **Proxy Caddy e DNS:** `ntfy.2lp.in { reverse_proxy ntfy:8080 }` em `obione/stacks/infra/static/caddy/Caddyfile` sobre `public_net`, sem `encode` forçado para preservar SSE/WebSocket; `CNAME ntfy.2lp.in -> obione.2lp.in` (`proxied=False`) na Cloudflare.

### 1.2 Runbook Operacional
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

### 1.3 Verificação
- `shared/blau-ops/hosts/obione.conf` inclui `ntfy` em `ALLOWED_CONTAINERS` e `ALLOWED_STACKS`.
- `tests/infra/test_obione_ntfy_stack.sh` e `docker compose config -q`.
