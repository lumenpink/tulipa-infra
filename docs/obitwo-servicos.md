# Serviços no `obitwo` (SFTPGo WebDAV, Fera e Trama)

Documento permanente consolidado a partir dos tickets #91, #117, #121 e #145.

---

## 1. Stack Storage SFTPGo WebDAV (Zotero / Tatupeba) (#91)

O cofre Obsidian sincronizado com o Zotero via `tatupeba` precisa de acesso local aos PDFs originais. O SFTPGo roda no `obitwo` para atender remotamente (Zotero Desktop em `zotero.2lp.in`) e montar o diretório localmente em modo leitura no container do `tatupeba`.

### 1.1 Árvore de Decisões
- **SFTPGo em vez de Mocambo:** suporte WebDAV nativo validado para o cliente Zotero.
- **Hospedado no `obitwo`:** compartilha volume local (`./data/zotero`) diretamente como `:ro` com o `tatupeba`, evitando NFS/SSHFS.
- **WebAdmin (:8081) restrita à Tailscale (`100.90.43.39`):** reduz superfície de ataque mantendo apenas WebDAV (:8080) via Caddy Edge (`zotero.2lp.in`).

### 1.2 Componentes
- **Compose (`obitwo/stacks/storage/compose.yaml`):** imagem `drakkan/sftpgo:latest`, container `webdav`, redes `public_net` e `internal_net`, portas `100.90.43.39:8081:8081` e `127.0.0.1:1880:8080`, volumes `./data/zotero:/srv/sftpgo/data` e `./data/sftpgo_db:/var/lib/sftpgo`.
- **Caddy (`obitwo/stacks/infra/static/caddy/Caddyfile`):** `zotero.2lp.in` com `encode zstd gzip`, `request_body { max_size 500MB }`, `reverse_proxy webdav:8080`.
- **Split DNS (`obione/stacks/dns/static/dnsmasq.conf`):** `host-record=zotero.2lp.in,100.90.43.39,fd7a:115c:a1e0::aa34:2b28`.
- **Tatupeba (`obitwo/stacks/tatupeba/compose.yaml`):** monta `../storage/data/zotero:/zotero_storage:ro`.
- **Verificação:** `tests/infra/test_obitwo_storage_stack.sh`.

---

## 2. Fera do Futebol (`https://fera.2lp.in`) — Vhost e Watcher de Publicação Contínua (#117, #121)

Publica o build Wasm de `lumen/fera-do-futebol` em `https://fera.2lp.in` pelo `caddy_edge` do `obitwo`, atualizado automaticamente pelo container `fera_watcher` a cada push na branch `web`.

### 2.1 Topologia
```text
gambi.2lp.in/lumen/fera-do-futebol (branch web, dist/*)
   | git fetch --depth 1 (60s)
   v
fera_watcher (1000:1000) -> escrita atômica via .staging/ -> ./data/fera (gitignored) -> bind :ro -> caddy_edge -> https://fera.2lp.in
```

### 2.2 Componentes e Decisões
- **Vhost Caddy (`obitwo/stacks/infra/static/caddy/Caddyfile`):** `fera.2lp.in` com `root * /srv/fera`, `file_server`, compressão e `Cache-Control: no-cache` (serve `.wasm` como `application/wasm`).
- **Serviço `fera_watcher` (`obitwo/stacks/infra/compose.yaml`):** imagem `./fera-watcher/Dockerfile` (`alpine:3.20` + `git`), `user: "${APP_UID:-1000}:${APP_GID:-1000}"`, `restart: unless-stopped`, monta `./data/fera-repo:/repo` e `./data/fera:/srv/fera`.
- **`entrypoint.sh`:** suporta `--once` para testes; compara `HEAD` vs `FETCH_HEAD`; copia `dist/` para `/srv/fera/.staging`, move assets (`.wasm`, `.js`) antes de `index.html` via `mv` atômico, remove obsoletos e atualiza `/tmp/watcher.heartbeat` (validado pelo `healthcheck`).
- **Por que `./data/fera` em vez de `./static/fera`?** Evita conflito local no `git pull` do `tulipa-infra`.
- **Por que container em loop em vez de `cron`/`systemd` no host?** A seção 7.3 de `.gost/GOST.md` proíbe daemons rodando direto no SO dos servidores.
- **Pré-requisito de deploy:** criar `./data/fera` e `./data/fera-repo` com o usuário dono do deploy antes do `docker compose up -d --build` (evita criação como `root:root` pelo Docker).
- **Rollback:** reverter o commit na branch `web` de `lumen/fera-do-futebol` (o watcher aplica em até 60s).

---

## 3. Trama em Modo Condomínio (`trama.2lp.in` + `blau.2lp.in`) (#145)

A stack `obitwo/stacks/trama/` opera em modo condomínio multi-tenant por domínio (`TRAMA_TENANTS_DIR=/data/tenants`, ADR-007 de `lumen/trama`), servindo `trama.2lp.in` e `blau.2lp.in` no mesmo processo sem serviço, porta ou contêiner novo.

### 3.1 Decisões e Política de Segredo Zero
- **Variáveis de ambiente:** `obitwo/stacks/trama/.env.example` e o `.env` de produção mantêm apenas `APP_UID`, `APP_GID`, `TRAMA_VERSION`, `TRAMA_BIND` e `TRAMA_TENANTS_DIR=/data/tenants` — `TRAMA_DB`, `TRAMA_SECRETS_DIR`, `TRAMA_MEDIA_DIR`, `TRAMA_HANDLE`, `TRAMA_BASE_URL`, `TRAMA_DISPLAY_NAME` e `TRAMA_PASSWORD` foram removidos (o servidor recusa subir se houver ambiguidade entre modo único e condomínio).
- **Adoção direta:** `trama.db`, `media/` e `secrets/` de `trama.2lp.in` residem em `/data/tenants/trama.2lp.in/` (UID/GID `1001:1001`, `0700`) com `tenant.toml`.
- **Segredo zero:** `TRAMA_PASSWORD` (passado apenas em memória na criação de tenant) e tokens Micropub (`post:write`, `media:upload`, `reactions:read`) não são persistidos em arquivos de credenciais, logs, commits ou tickets.
- **Verificação:** `tests/infra/test_obitwo_trama_stack.sh`, `docker compose config -q`, `https://trama.2lp.in/healthz`, `https://blau.2lp.in/healthz` e `/.well-known/oauth-authorization-server`.
