# Especificação Técnica — Ticket #104: Sincronizar Scripts e Units `systemd` de `obizero`

## 1. Contexto e Objetivos
Auditoria entre o servidor `obizero` e o repositório `tulipa-infra` identificou:
- `roles/systemd/sccache.service` no repo estava desatualizado em relação ao servidor (`SCCACHE_IDLE_TIMEOUT=0`, `Restart=always`, `RestartSec=2s`).
- `/usr/local/bin/media-watchdog.sh` no servidor ainda apontava para o caminho legado `baquara-infra`, enquanto `scripts/media-watchdog.sh` no repo já estava atualizado para `tulipa-infra`.
- Units customizadas ativas em `/etc/systemd/system/` (`cloudflared.service`, `cloudflared-update.service`, `cloudflared-update.timer`, `msmtpd.service`, `tailscale-mss-clamp.service`) não estavam versionadas em `roles/systemd/`.

## 2. Árvore de Decisões (Para a Natasha)
- **Token do `cloudflared.service` via `EnvironmentFile` (em vez de hardcode no unit):**
  - O unit ativo no servidor continha `--token <JWT>` em texto puro. Como `tulipa-infra` é espelhado publicamente (Codeberg/GitHub), o token nunca deve ser versionado.
  - Solução: `roles/systemd/cloudflared.service` lê `TUNNEL_TOKEN` de `EnvironmentFile=/etc/cloudflared/tunnel.env`, mantendo o segredo fora do Git.
- **`nvidia-cdi-refresh.service` fora de `roles/systemd/`:**
  - Trata-se de unit oficial gerenciada pelo pacote `nvidia-container-toolkit`, não customização local.
- **Precedência:**
  - `sccache.service` recebe as melhorias do servidor no repo.
  - `media-watchdog.sh` mantém a versão atualizada do repo (`tulipa-infra`) e será alinhado no servidor.

## 3. Critérios de Aceite DD-TDD
- [x] `tests/infra/test_obizero_systemd_sync.sh` valida:
  - `roles/systemd/sccache.service` contém `SCCACHE_IDLE_TIMEOUT=0` e `Restart=always`.
  - Presença das units `cloudflared.service`, `cloudflared-update.service`, `cloudflared-update.timer`, `msmtpd.service` e `tailscale-mss-clamp.service` em `roles/systemd/`.
  - Ausência de token JWT hardcoded (`eyJ`) em `roles/systemd/cloudflared.service` e uso de `EnvironmentFile=/etc/cloudflared/tunnel.env`.
