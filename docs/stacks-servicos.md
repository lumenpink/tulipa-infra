# Stacks de Serviços: Mocambo, Gossnab (`gossnabd`) e Esporo

Documento permanente consolidado a partir dos tickets #61, #87 e #140.

---

## 1. Mocambo Server (`obizero` + Proxy `obitwo`) (#61)

O **Mocambo Server** é o cofre central de armazenamento, sincronização WebDAV, compatibilidade S3 e busca semântica do ecossistema. Roda no `obizero` (onde residem os discos) e é exposto via proxy reverso de borda no `obitwo` sob `mocambo-server.2lp.in`.

```mermaid
flowchart LR
    Client["Mocambo Client / App"] -->|HTTPS mocambo-server.2lp.in| Obitwo["obitwo (Caddy Proxy Reverso)"]
    Obitwo -->|VPN Tailscale 100.69.210.39:8080| Obizero["obizero (Docker Compose mocambo)"]
    Obizero --> Storage["Volumes /srv/mocambo (storage + db)"]
```

### 1.1 Manifesto e Roteamento
- **Compose (`obizero/stacks/mocambo/compose.yaml`):**
  - Serviço `mocambo`, imagem `gambi.2lp.in/lumen/mocambo:latest`, porta `"8080:8080"`.
  - Volumes `/srv/mocambo/storage:/data/storage` e `/srv/mocambo/data:/data`.
  - Rede externa `public_net`; healthcheck `wget -q --spider http://127.0.0.1:8080/health || exit 1`.
- **Proxy Reverso (`obitwo/stacks/infra/static/caddy/Caddyfile`):**
  - Vhost `mocambo-server.2lp.in`, `encode zstd gzip`, `max_size 500MB`, `reverse_proxy {$OBIZERO_TAILSCALE_IP:100.69.210.39}:8080`.
- **DNS Split-Horizon (`obione/stacks/dns/static/dnsmasq.conf`):**
  - `host-record=mocambo-server.2lp.in,100.69.210.39,fd7a:115c:a1e0::b432:d227`.
- **Verificação:** `tests/infra/test_obizero_mocambo_stack.sh`.

---

## 2. Gossnab Daemon (`gossnabd`) (#87)

O `gossnabd` é o serviço central de catálogo e orquestração consumido pelo ecossistema GOST e pelo `cccp`, implantado como stack Docker isolada no `obizero` e exposto via Caddy sob `gossnab.{$DOMAIN:lohn.in}`.

### 2.1 Manifesto e Roteamento
- **Compose (`obizero/stacks/gossnab/compose.yaml`):**
  - Extensão estrita `.yaml` (LILYA-006).
  - Serviço e container `gossnabd`, imagem `gambi.2lp.in/lumen/gossnab:latest`, usuário não-root `1000`.
  - Rede externa `public_net`, volume `./data:/app/data`, healthcheck `/healthz`.
- **Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`):**
  - Vhost `gossnab.{$DOMAIN:lohn.in}` com `reverse_proxy gossnabd:8080`, proteção Authelia e exceções delimitadas (ver [obizero-auth-caddy.md](obizero-auth-caddy.md)).

### 2.2 Árvore de Decisões
- **Não expor porta 8080 no host do `obizero`:** evitaria colisão direta com o container `mocambo` (`0.0.0.0:8080`) e privaria o serviço de TLS/ACME e cabeçalhos padronizados.
- **Stack isolada do `mocambo`:** preserva segregação de responsabilidades e ciclo de vida independente.
- **Fail-fast no cliente CLI:** URLs privadas não são hardcoded no cliente; sem configuração explícita, o cliente falha explicitamente.
- **Verificação:** `tests/infra/test_obizero_gossnab_stack.sh`.

---

## 3. Esporo (`obizero`, `obione`, `obitwo`) (#140)

O **Esporo** é o agente de monitoramento implantado em cada obi (`obizero`, `obione`, `obitwo`) com identidade própria por nó (`ESPORO_NODE_ID`), sonda periódica ao Gossnab (`https://gossnab.lohn.in/healthz`) e troca de heartbeats entre pares na porta `8471` sobre a malha Tailscale.

### 3.1 Manifesto, Rede e Healthcheck
- **Compose (`{obizero,obione,obitwo}/stacks/esporo/compose.yaml`):**
  - Imagem pinada sem `:latest`: `ghcr.io/lumenpink/esporo:${ESPORO_VERSION:-0.1.0-dev-0c74bb5}`, usuário não-root `${APP_UID:-1000}:${APP_GID:-1000}` (`1000:1000`), `restart: unless-stopped`, rede externa `public_net`.
  - **Bind restrito à Tailscale:** porta `8471:8471` publicada exclusivamente no IP Tailscale de cada nó (`100.69.210.39` no `obizero`, `100.124.111.43` no `obione`, `100.90.43.39` no `obitwo`), com `ESPORO_PEERS` apontando para os outros dois pares via IP Tailscale e `dns: [100.124.111.43, 1.1.1.1]` para resolução split-horizon de `gossnab.lohn.in`.
  - **Healthcheck:** `curl -fsS http://127.0.0.1:8471/healthz || exit 1` (`interval: 30s`, `timeout: 5s`, `retries: 3`, `start_period: 10s`).
- **Controle operacional (`blau-ops`):** `esporo` autorizado em `ALLOWED_CONTAINERS` e `ALLOWED_STACKS` nos arquivos `shared/blau-ops/hosts/{obizero,obione,obitwo}.conf`.
- **Verificação:** `tests/infra/test_esporo_stacks.sh`.

### 3.2 Segredos e Canais de Alerta
- **Injeção via `env_file` fora do Git:** cada stack declara `env_file: [{ path: .env, required: false }]`. Segredos não são versionados nem interpolados via `environment:` no `compose.yaml`.
- **Mecanismo de canais (`.env.example`):** os canais suportados são configurados pelas variáveis `ESPORO_NTFY_*`, `ESPORO_SMTP2GO_API_KEY` / `ESPORO_ALERT_FROM` / `ESPORO_ALERT_EXTERNAL_TO`, `ESPORO_TELEGRAM_*`, `ESPORO_LAUDA_*` / `ESPORO_ALERT_TO` e `ESPORO_HA_*`. Canais sem configuração permanecem ausentes do ambiente e desligam de forma limpa no boot.
- **Estado de ativação:** consultar o ticket #140 para o registro dos canais ativos em cada obi.

### 3.3 Grupo `notify.esporo_notify` no Home Assistant (Para a Natasha)
- **Por que usar um grupo dedicado (`esporo_notify`):** `ESPORO_HA_NOTIFY_SERVICE` no Esporo aceita apenas **um** nome de serviço (`POST /api/services/notify/{service}`, sem split por vírgula). Usar `notify.notify` global dispararia para todos os dispositivos registrados no HA (incluindo futuras pessoas usuárias como a Lisi). O grupo `esporo_notify` em `obizero/stacks/home/data/ha_config/configuration.yaml` agrupa explicitamente apenas os aparelhos da Lumen (`mobile_app_2311drk48g` e `mobile_app_tablet_lenovo_tab_plus_lumen`).
- **Como adicionar ou remover um dispositivo depois:**
  1. Listar os identificadores `notify.mobile_app_*` ativos no Home Assistant:
     - Na interface (`https://home.lohn.in`): **Ferramentas do Desenvolvedor → Ações** (buscar `notify.mobile_app_`), ou via API usando `ESPORO_HA_TOKEN` de `~/stacks/esporo/.env`:
       ```sh
       curl -fsS -H "Authorization: Bearer $ESPORO_HA_TOKEN" https://home.lohn.in/api/services | jq '.[] | select(.domain=="notify") | .services | keys'
       ```
  2. Editar `obizero/stacks/home/data/ha_config/configuration.yaml` adicionando/removendo a linha `- action: mobile_app_<dispositivo>` dentro de `notify:` → `name: esporo_notify` (sem o prefixo `notify.`; no HA 2026+ a chave do item é `action:`, não `service:`).
  3. Sincronizar para o runtime no `obizero` (`cp -a obizero/stacks/home/data/ha_config/configuration.yaml ~/stacks/home/data/ha_config/configuration.yaml` ou `blau-ops sync`), validar em **Ferramentas do Desenvolvedor → YAML → Verificar Configuração** e reiniciar o contêiner (`docker restart home`). Não é necessário alterar `~/stacks/esporo/.env` nem reiniciar os Esporos.

---

## 4. Gambi / Forgejo — Mailer SMTP (#179)

- **Compose (`obizero/stacks/forgejo/compose.yaml`):**
  - Habilita `[mailer]` e notificações por e-mail no Forgejo via variáveis `FORGEJO__mailer__*` e `FORGEJO__service__ENABLE_NOTIFY_MAIL=true`, processadas pelo binário `environment-to-ini` no boot do contêiner (`code.forgejo.org/forgejo/forgejo:17.0.0`).
  - **Conta e autenticação (`gambi@2lp.in`):** conta dedicada criada no `mailserver` local em vez de reutilizar `noreply@lumen.pink`, isolando credenciais de serviço e evitando depender do catch-all `@2lp.in`. A senha (`FORGEJO__mailer__PASSWD`) fica exclusivamente em `~/stacks/forgejo/.env` (fora do Git, `chmod 600`) e é carregada via `env_file: [{ path: .env, required: false }]`.
  - **Transporte SMTP interno (`mail.lohn.in:587` + `smtp+starttls`):** o `forgejo` compartilha `internal_net` e `public_net` com o `mailserver`, onde `mail.lohn.in` resolve diretamente para o IP interno do `mailserver` e corresponde ao certificado TLS emitido para `CN=mail.lohn.in`. Foi descartado usar o hostname `mailserver` com `SKIP_VERIFY=true` para manter validação estrita de certificado.
  - **Exposição do `app.ini` em `/media/hd2` (`fuseblk`):** o binário `environment-to-ini` grava `FORGEJO__mailer__PASSWD` em texto plano em `/media/hd2/forgejo/custom/conf/app.ini` a cada boot. Como `/media/hd2` (`/dev/sdd1`) é montado em `fuseblk` (`default_permissions`, sem suporte a `chmod` POSIX por arquivo), o `app.ini` permanece `0755` (`lumen:lumen`) no host enquanto `~/stacks/forgejo/.env` (em filesystem POSIX) permanece `0600`. Se o disco do Forgejo migrar para ext4/btrfs no futuro, aplicar `chmod 600` em `app.ini`.
- **Fronteira com o relay externo (`smtp2go`) — para a Natasha:**
  - O `mailserver` possui `relayhost = [mail.smtp2go.com]:2525`, mas os domínios listados em `/etc/postfix/vhost` (`2lp.in`, `lohn.in`, `lumen.pink`, `lumenlohn.com.br`, `mail.lohn.in`, `whostyles.org`) são entregues localmente via `postfix/lmtp` (Dovecot) sem sair pela internet.
  - Como `DISABLE_REGISTRATION = true` e todas as contas atuais usam `@lumen.pink` (`hi@lumen.pink`, `hi+blau@lumen.pink`, `hi+agy@lumen.pink`), `ENABLE_NOTIFY_MAIL=true` não consome cota do relay externo.
  - **Atenção:** se no futuro uma conta administrativa for criada com domínio externo fora de `/etc/postfix/vhost`, menções e notificações do Forgejo para esse endereço passarão a sair pelo `[mail.smtp2go.com]:2525`.
- **Verificação:** `tests/infra/test_obizero_forgejo_stack.sh` (entrega real confirmada via `postfix/lmtp` no ticket #179 sem acionar `smtp2go`).
