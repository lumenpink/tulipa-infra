# Spec #140: Stacks dos três Esporos (`obizero`, `obione`, `obitwo`)

- **Ticket:** #140
- **Branch:** `feat/140-ops-esporo-stacks-dos-tres-esporos-nos-obis`

## Contexto e Objetivo
Implantar um contêiner do agente Esporo (`lumen/esporo`) em cada obi (`obizero`, `obione`, `obitwo`) usando o mesmo artefato imutável, identidade própria por nó, troca de heartbeats na porta `8471` sobre a malha Tailscale, sonda ao Gossnab (`https://gossnab.lohn.in/healthz`) e segredos de canais injetados fora do Git.

## Decisões e Alternativas Descartadas
1. **Imagem pinada sem `:latest`:**
   - **Escolhido:** `ghcr.io/lumenpink/esporo:${ESPORO_VERSION:-0.1.0-dev-0c74bb5}` nos três nós (`USER 1000:1000`, `HEALTHCHECK` próprio em `http://127.0.0.1:8471/healthz`).
   - **Descartado:** Tag mutável `:latest`, proibida pelo padrão GOST.
2. **Isolamento da porta `8471` na Tailscale e resolução split-horizon:**
   - **Escolhido:** Publicar `8471:8471` exclusivamente no IP Tailscale de cada nó (`100.69.210.39` no `obizero`, `100.124.111.43` no `obione`, `100.90.43.39` no `obitwo`), com `ESPORO_PEERS` apontando para os outros dois pares via IP Tailscale e `dns: [100.124.111.43, 1.1.1.1]` para resolver `gossnab.lohn.in` pela tailnet.
   - **Descartado:** Publicar `0.0.0.0:8471` na internet pública dos nós OCI (`obione` e `obitwo`) ou usar `https://gossnab.2lp.in/healthz` (sem registro DNS).
3. **Injeção de canais/segredos via `env_file` (`.env` fora do Git):**
   - **Escolhido:** Usar `env_file: [{ path: .env, required: false }]` no `compose.yaml` e documentar `ESPORO_NTFY_*`, `ESPORO_SMTP2GO_API_KEY`, `ESPORO_TELEGRAM_*`, `ESPORO_LAUDA_*` e `ESPORO_HA_*` no `.env.example` sem valores secretos. Assim, canais não configurados ficam ausentes do ambiente e desligam de forma limpa no boot (`channel_disabled`), sem risco de injetar strings vazias via `${VAR}`.
   - **Descartado:** Declarar `${ESPORO_SMTP2GO_API_KEY}` no `environment:` do `compose.yaml` ou guardar tokens no repositório.
4. **Implantação incremental de canais:**
   - **Escolhido:** Subir os três nós com o canal `ntfy` (`https://ntfy.2lp.in`, tópico `esporo`, usando o usuário `write-only` provisionado no `#141`), deixando `smtp2go`, Telegram, Lauda e Home Assistant prontos para ativação via `.env` assim que suas credenciais forem fornecidas.

## Critérios de Aceitação
- `obizero/stacks/esporo/compose.yaml`, `obione/stacks/esporo/compose.yaml` e `obitwo/stacks/esporo/compose.yaml` usam a mesma imagem pinada sem `:latest`, rodam como não-root `1000:1000`, declaram `healthcheck` em `/healthz` e vinculam `8471` apenas ao IP Tailscale do respectivo obi.
- `shared/blau-ops/hosts/{obizero,obione,obitwo}.conf` incluem `esporo` em `ALLOWED_CONTAINERS` e `ALLOWED_STACKS`.
- `tests/infra/test_esporo_stacks.sh` (com mutações) passa integralmente.
- Nos 3 obis: os três contêineres sobem `(healthy)`, `/healthz` e `/heartbeat` respondem `200`, cada nó enxerga o heartbeat dos outros dois e o canal `ntfy` aparece ativo no boot.
