# Spec #139: Correção de caminhos do `install.sh` e auto-match do `zotero-keepalive`

- **Ticket:** #139
- **Branch:** `fix/139-zotero-keepalive-install-paths`

## Contexto e Problema
Após o merge do #131, a execução de `installers/client/install.sh` no host falhou e o Zotero não subiu ao reiniciar o i3wm:
1. `installers/client/install.sh` referenciava `$SCRIPT_DIR/configs/...` e `$SCRIPT_DIR/configs/scripts/...`, diretórios inexistentes após a separação em `common/`, `debian/` e `termux/`. Com `set -e`, o script abortava na cópia do `i3_config`.
2. `installers/client/common/scripts/zotero-keepalive.sh` usava `pgrep -f '/zotero'`. Como o script é invocado por `~/.config/i3/scripts/zotero-keepalive.sh`, a própria linha de comando contém `/zotero`, causando auto-match e `exit 0` antes de abrir o Zotero.
3. `installers/client/debian/configs/i3_config` usava `exec` em vez de `exec_always`, não disparando em `i3-msg restart`.

## Decisões e Alternativas Descartadas
1. **Detecção de processo no `zotero-keepalive.sh`:**
   - **Escolhido:** `pgrep -x zotero-bin` ou `pgrep -f '/opt/zotero/zotero'`.
   - **Descartado:** `pgrep -f '[z]otero'` ou `pgrep -x zotero` — `[z]otero` continua dando match em `zotero-keepalive.sh`, e o binário real em execução é `zotero-bin` (iniciado pelo wrapper `/opt/zotero/zotero`).
2. **Disparo no `i3_config`:**
   - **Escolhido:** `exec_always --no-startup-id ~/.config/i3/scripts/zotero-keepalive.sh`, aproveitando que o script é idempotente e garantindo execução também em `i3-msg restart`.
   - **Descartado:** manter `exec` e exigir logout/login para aplicar.
3. **Caminhos em `installers/client/install.sh`:**
   - **Escolhido:** apontar explicitamente cada arquivo para `common/`, `debian/` ou `termux/`, além de copiar `debian/scripts/*` ou `termux/scripts/*` conforme `$IS_TERMUX` e guardar `env_template` com `[ -f ... ]`.
   - **Descartado:** criar symlink `configs -> common/configs` (não resolveria arquivos específicos de `debian/` e `termux/`).

## Critérios de Aceitação
- `installers/client/install.sh` não possui referências residuais a `$SCRIPT_DIR/configs`.
- `zotero-keepalive.sh` não utiliza `pgrep -f '/zotero'` nem dá auto-match quando invocado via `~/.config/i3/scripts/zotero-keepalive.sh`.
- `i3_config` usa `exec_always --no-startup-id ~/.config/i3/scripts/zotero-keepalive.sh`.
- `tests/client/test_zotero_scratchpad.sh` passa integralmente.
