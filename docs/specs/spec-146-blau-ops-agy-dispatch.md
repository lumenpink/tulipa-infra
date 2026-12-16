# Spec #146: Exceção controlada de despacho da AGY no `blau-ops` do `obizero`

- **Ticket:** #146
- **Branch:** `feat/146-feat-ops-excecao-agy-no-blau-ops-despacho-controlado-por-ticket-com-kill-switch`

## Passo 0 — Descoberta Verificada no `obizero`
- **Binário:** `/home/lumen/.local/bin/agy` (dono `lumen:lumen`)
- **Versão:** `1.5.31`
- **Conta de execução:** `lumen` (configuração e credenciais em `/home/lumen/.gemini/` e `/home/lumen/.gemini/antigravity-cli/`, com `toolPermission: always-proceed`).
- **Invocação não interativa:** `/home/lumen/.local/bin/agy --mode auto --print-timeout 1800s --print="$PROMPT" </dev/null` (validado com retorno `HEADLESS_OK` em 15s). A flag `--print` exige o argumento anexado com `=` (`--print=...`) para não consumir a flag seguinte como prompt.

## Decisões e Alternativas Descartadas
1. **Launcher único de 1 argumento (`/usr/local/bin/blau-agy-launch`) + helper de controle (`/usr/local/sbin/blau-agy-ctl`):**
   - **Escolhido:** Manter `/usr/local/bin/blau-agy-launch <ticket>` aceitando estritamente 1 argumento numérico (`^[0-9]+$`) com template de prompt fixo em `/home/lumen/src/tulipa-infra`, e separar `status`, `log <id>` e `stop` em `/usr/local/sbin/blau-agy-ctl`.
   - **Descartado:** Tornar `/var/log/blau-ops/` legível diretamente por `blau` ou dar `kill` genérico via `sudoers`. Os logs ficam em `0640 root:root` e o controle de PID fica restrito ao processo gravado em `/run/blau-ops/agy.pgid`.
2. **Desacoplamento em segundo plano (`setsid`) com lock `flock` e timeout de 30 minutos:**
   - **Escolhido:** `blau-agy-launch` adquire lock exclusivo (`flock -n /run/blau-ops/agy.lock`), lança o worker via `setsid` com stdin/stdout/stderr redirecionados (para liberar a sessão SSH imediatamente e devolver o `<id>`), e o worker roda `timeout -k 15 1800 runuser -u lumen -- env -i HOME=/home/lumen USER=lumen LOGNAME=lumen PATH=... /home/lumen/.local/bin/agy --mode auto --print-timeout 1800s --print="$FIXED_PROMPT"`.
   - **Descartado:** Rodar `agy` síncrono na sessão SSH (seguraria o SSH até 30 minutos) ou sem `env -i`/`PATH` explícito (não encontraria `cccp`, `gossnab` e `lunokhod` em `~/.local/bin` e `~/.cargo/bin` sob `runuser`).
3. **Blindagem de caminhos sob `root`:**
   - **Escolhido:** Quando `id -u == 0`, caminhos de estado, log, kill switch, checkout e binário `agy` são constantes imutáveis; variáveis de override (`BLAU_AGY_*`) são aceitas apenas em execução não-root para testes unitários herméticos.
   - **Descartado:** Ler caminhos do ambiente mesmo quando executado via `sudo`.
4. **Escopo restrito ao `obizero` e kill switch:**
   - **Escolhido:** Wrapper (`blau-ops.sh`), gerador de sudoers (`render-sudoers.sh`) e provisionador (`provision-blau-ops.sh`) habilitam `agy-*` exclusivamente quando `NODE_NAME=obizero`, mantendo zero curingas (`*`) no `/etc/sudoers.d/blau-ops`. A presença de `/etc/blau-ops/agy.disabled` bloqueia `agy-run` imediatamente e aparece em `agy-status`.
   - **Descartado:** Expor subcomandos ou regras de sudoers no `obione` e `obitwo`.

## Critérios de Aceitação
- `agy-run` recusa ausência de `--approved`, argumento não numérico, concorrência simultânea e presença de `/etc/blau-ops/agy.disabled`.
- Em `obione` e `obitwo`, todos os subcomandos `agy-*` são recusados e o sudoers gerado não contém `blau-agy-launch` nem `blau-agy-ctl`.
- `agy-stop` encerra o grupo de processos em execução e registra o evento no log do despacho e em `/var/log/blau-ops.log`.
- `tests/infra/test_blau_ops_agy.sh`, `tests/infra/test_blau_ops_wrapper.sh` e `visudo -c` passam integralmente.
