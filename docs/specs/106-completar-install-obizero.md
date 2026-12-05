# Especificação Técnica — Ticket #106: Completar `install_obizero.sh` para Crash Recovery Idempotente

## 1. Contexto e Objetivos
Após sincronizar scripts, units `systemd`, stacks e padronizar `compose.yaml` nos tickets `#103`, `#104` e `#105`, o instalador [`obizero/install_obizero.sh`](file:///home/lumen/src/tulipa-infra/obizero/install_obizero.sh) ainda não instalava as units de `roles/systemd/`, os scripts operacionais de `scripts/`, os crons operacionais nem o vínculo de `/home/$HUMAN_USER/stacks` para recuperação completa após falha total do disco.

## 2. Árvore de Decisões (Para a Natasha)
- **Preservar `/home/$HUMAN_USER/stacks` se já for diretório existente:**
  - Em servidor vivo com `.env` e volumes locais, sobrescrever o diretório causaria perda de estado. Em instalação limpa (onde ainda não existe), cria-se symlink para `$REPO_ROOT/obizero/stacks`.
- **`cloudflared.service` habilitado condicionalmente:**
  - Só executa `systemctl enable --now cloudflared.service` se `/etc/cloudflared/tunnel.env` existir, evitando crash-loop em máquinas recém-provisionadas antes da restauração do token.
- **Crons idempotentes por filtro (`grep -Ev`):**
  - Garante única entrada por rotina no crontab de `root` (`baquara-cleaner.sh`) e de `$HUMAN_USER` (`prune-stuck-tasks.sh`).

## 3. Critérios de Aceite DD-TDD
- [x] `tests/infra/test_install_obizero_completeness.sh` valida sintaxe (`bash -n`), instalação de todos os scripts operacionais, todas as units de `roles/systemd/`, crons idempotentes e symlink condicional de `stacks`.
