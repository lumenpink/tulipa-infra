#!/usr/bin/env bash
# TESTE: Excecao AGY no blau-ops - Fase 1 (#146) e Fase 2 (#149)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BLAU_DIR="$REPO_ROOT/shared/blau-ops"
WRAPPER="$BLAU_DIR/blau-ops.sh"
LAUNCH="$BLAU_DIR/blau-agy-launch.sh"
CTL="$BLAU_DIR/blau-agy-ctl.sh"
REPOS_CONF_SRC="$BLAU_DIR/agy-repos.conf"
RENDER_SUDOERS="$BLAU_DIR/render-sudoers.sh"
PROVISION="$BLAU_DIR/provision-blau-ops.sh"

FAILED=0
check() {
  if eval "$2"; then
    echo "OK: $1"
  else
    echo "FALHA: $1"
    FAILED=1
  fi
}

check "blau-agy-launch.sh existe e e executavel" "test -x '$LAUNCH'"
check "blau-agy-ctl.sh existe e e executavel" "test -x '$CTL'"
check "agy-repos.conf existe e contem repos minimos" \
  "test -f '$REPOS_CONF_SRC' && grep -q '^tulipa-infra=' '$REPOS_CONF_SRC' && grep -q '^trama=' '$REPOS_CONF_SRC' && grep -q '^lauda=' '$REPOS_CONF_SRC' && grep -q '^gossnab=' '$REPOS_CONF_SRC'"

if [ -x "$LAUNCH" ]; then
  check "launcher protege caminhos quando id -u == 0" \
    "grep -qE 'id -u.*-eq 0' '$LAUNCH'"
  check "launcher contem template fixo generalizado e timeout 1800" \
    "grep -q 'Execute o ticket #' '$LAUNCH' && grep -q 'lumen/' '$LAUNCH' && grep -q '1800' '$LAUNCH'"
fi

if [ -x "$PROVISION" ]; then
  check "provisioner instala blau-agy-launch, blau-agy-ctl e agy-repos.conf no obizero" \
    "grep -q 'blau-agy-launch' '$PROVISION' && grep -q 'blau-agy-ctl' '$PROVISION' && grep -q 'agy-repos.conf' '$PROVISION' && grep -q '/var/log/blau-ops' '$PROVISION'"
fi

if [ -x "$RENDER_SUDOERS" ]; then
  SUDO_OBIZERO="$("$RENDER_SUDOERS" "$BLAU_DIR/hosts/obizero.conf" 2>/dev/null || true)"
  SUDO_OBIONE="$("$RENDER_SUDOERS" "$BLAU_DIR/hosts/obione.conf" 2>/dev/null || true)"
  SUDO_OBITWO="$("$RENDER_SUDOERS" "$BLAU_DIR/hosts/obitwo.conf" 2>/dev/null || true)"

  check "sudoers obizero inclui blau-agy-launch e blau-agy-ctl sem curinga" \
    "printf '%s\n' '$SUDO_OBIZERO' | grep -q '/usr/local/bin/blau-agy-launch' && printf '%s\n' '$SUDO_OBIZERO' | grep -q '/usr/local/sbin/blau-agy-ctl' && ! printf '%s\n' '$SUDO_OBIZERO' | grep -q '\*'"
  check "sudoers obione nao inclui AGY" \
    "! printf '%s\n' '$SUDO_OBIONE' | grep -qE 'blau-agy-launch|blau-agy-ctl'"
  check "sudoers obitwo nao inclui AGY" \
    "! printf '%s\n' '$SUDO_OBITWO' | grep -qE 'blau-agy-launch|blau-agy-ctl'"
fi

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT
LOG_FILE="$TMP_ROOT/blau-ops.log"

if [ -x "$WRAPPER" ]; then
  run_wrap() {
    local host="$1"
    local cmd="$2"
    BLAU_OPS_DRY_RUN=1 \
    BLAU_OPS_CONF="$BLAU_DIR/hosts/$host.conf" \
    BLAU_OPS_LOG="$LOG_FILE" \
    SSH_ORIGINAL_COMMAND="$cmd" \
    "$WRAPPER" >/dev/null 2>&1
  }

  for other in obione obitwo; do
    check "$other recusa agy-status" "! run_wrap '$other' 'agy-status'"
    check "$other recusa agy-run" "! run_wrap '$other' 'agy-run 140 --approved'"
    check "$other recusa agy-log" "! run_wrap '$other' 'agy-log 20261216T000000Z-140'"
    check "$other recusa agy-stop" "! run_wrap '$other' 'agy-stop'"
    check "$other recusa agy-cancel" "! run_wrap '$other' 'agy-cancel 20261216T000000Z-140'"
  done

  check "obizero aceita agy-status" "run_wrap obizero 'agy-status'"
  check "obizero recusa agy-status com arg" "! run_wrap obizero 'agy-status extra'"
  check "obizero recusa agy-run sem modo" "! run_wrap obizero 'agy-run 140'"
  check "obizero recusa agy-run com --approved e --labeled juntos" "! run_wrap obizero 'agy-run trama#12 --approved --labeled'"
  check "obizero recusa agy-run com arg nao numerico" "! run_wrap obizero 'agy-run abc --approved'"
  check "obizero recusa agy-run com repo#nao-numerico" "! run_wrap obizero 'agy-run trama#abc --approved'"
  check "obizero recusa agy-run com arg extra" "! run_wrap obizero 'agy-run 140 141 --approved'"
  check "obizero aceita agy-run atalho com --approved" "run_wrap obizero 'agy-run 140 --approved'"
  check "obizero aceita agy-run repo#ticket com --approved" "run_wrap obizero 'agy-run trama#12 --approved'"
  check "obizero aceita agy-run repo#ticket com --labeled" "run_wrap obizero 'agy-run trama#12 --labeled'"
  check "obizero aceita agy-log valido" "run_wrap obizero 'agy-log 20261216T000000Z-trama-12'"
  check "obizero recusa agy-log com traversal" "! run_wrap obizero 'agy-log ../etc/passwd'"
  check "obizero recusa agy-log sem id" "! run_wrap obizero 'agy-log'"
  check "obizero aceita agy-stop" "run_wrap obizero 'agy-stop'"
  check "obizero aceita agy-cancel valido (nivel 1)" "run_wrap obizero 'agy-cancel 20261216T000000Z-trama-12'"
  check "obizero recusa agy-cancel sem id" "! run_wrap obizero 'agy-cancel'"
  check "obizero recusa agy-cancel com traversal" "! run_wrap obizero 'agy-cancel ../x'"
fi

if [ -x "$LAUNCH" ] && [ -x "$CTL" ]; then
  STATE_DIR="$TMP_ROOT/state"
  AGY_LOGS="$TMP_ROOT/agy-logs"
  DISABLED_FILE="$TMP_ROOT/agy.disabled"
  AUDIT_LOG="$TMP_ROOT/audit.log"
  WORKDIR_TULIPA="$TMP_ROOT/repos/tulipa-infra"
  WORKDIR_TRAMA="$TMP_ROOT/repos/trama"
  REPOS_CONF="$TMP_ROOT/agy-repos.conf"
  mkdir -p "$STATE_DIR" "$AGY_LOGS" "$WORKDIR_TULIPA" "$WORKDIR_TRAMA"

  cat > "$REPOS_CONF" <<EOF
tulipa-infra=$WORKDIR_TULIPA
trama=$WORKDIR_TRAMA
EOF

  FAKE_RUNNER="$TMP_ROOT/fake-agy.sh"
  cat > "$FAKE_RUNNER" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo "FAKE_AGY_PWD=$PWD"
echo "FAKE_AGY_ARGS=$*"
if [ "${FAKE_SLEEP:-0}" != "0" ]; then
  sleep "$FAKE_SLEEP"
fi
echo "FAKE_AGY_DONE"
EOF
  chmod +x "$FAKE_RUNNER"

  run_launch() {
    BLAU_AGY_STATE_DIR="$STATE_DIR" \
    BLAU_AGY_LOG_DIR="$AGY_LOGS" \
    BLAU_AGY_DISABLED_FILE="$DISABLED_FILE" \
    BLAU_AGY_AUDIT_LOG="$AUDIT_LOG" \
    BLAU_AGY_REPOS_CONF="$REPOS_CONF" \
    BLAU_AGY_RUNNER="$FAKE_RUNNER" \
    "$LAUNCH" "$@"
  }

  run_ctl() {
    BLAU_AGY_STATE_DIR="$STATE_DIR" \
    BLAU_AGY_LOG_DIR="$AGY_LOGS" \
    BLAU_AGY_DISABLED_FILE="$DISABLED_FILE" \
    BLAU_AGY_AUDIT_LOG="$AUDIT_LOG" \
    "$CTL" "$@"
  }

  check "launcher recusa 0 argumentos" "! run_launch >/dev/null 2>&1"
  check "launcher recusa sem modo" "! run_launch 146 >/dev/null 2>&1"
  check "launcher recusa --approved e --labeled juntos" "! run_launch trama#12 --approved --labeled >/dev/null 2>&1"
  check "launcher recusa repo fora do mapa" "! run_launch repo-inexistente#1 --approved >/dev/null 2>&1"
  check "launcher recusa ticket nao numerico" "! run_launch trama#abc --approved >/dev/null 2>&1"
  check "launcher recusa 2 argumentos posicionais" "! run_launch 146 147 --approved >/dev/null 2>&1"

  touch "$DISABLED_FILE"
  check "launcher recusa quando kill switch esta presente" "! run_launch 146 --approved >/dev/null 2>&1"
  ST_DIS="$(run_ctl status)"
  check "ctl status mostra desabilitado com kill switch" "grep -qiE 'disabled|desabilitad' <<< \"\$ST_DIS\""
  rm -f "$DISABLED_FILE"

  # Teste 1: atalho <ticket> --approved -> tulipa-infra
  OUT_FAST="$(FAKE_SLEEP=0 run_launch 146 --approved)"
  ID_FAST="$(printf '%s\n' "$OUT_FAST" | sed -n 's/^dispatch_id=//p' | head -n1)"
  check "launcher atalho retorna dispatch_id e queued=no" \
    "[[ -n '$ID_FAST' ]] && grep -q 'queued=no' <<< \"\$OUT_FAST\""
  sleep 1
  LOG_OUT="$(run_ctl log "$ID_FAST")"
  check "ctl log exibe prompt tulipa-infra e mode=approved" \
    "grep -q 'Execute o ticket #146 do repositório lumen/tulipa-infra' <<< \"\$LOG_OUT\" && grep -q 'mode=approved' <<< \"\$LOG_OUT\" && grep -q 'FAKE_AGY_PWD=$WORKDIR_TULIPA' <<< \"\$LOG_OUT\""
  ST_FAST="$(run_ctl status)"
  check "ctl status registra last_repo=tulipa-infra e last_mode=approved" \
    "grep -q 'last_id=$ID_FAST' <<< \"\$ST_FAST\" && grep -q 'last_repo=tulipa-infra' <<< \"\$ST_FAST\" && grep -q 'last_mode=approved' <<< \"\$ST_FAST\" && grep -q 'last_exit=0' <<< \"\$ST_FAST\""

  # Teste 2: repo#ticket --labeled -> trama
  OUT_LAB="$(FAKE_SLEEP=0 run_launch trama#12 --labeled)"
  ID_LAB="$(printf '%s\n' "$OUT_LAB" | sed -n 's/^dispatch_id=//p' | head -n1)"
  sleep 1
  LOG_LAB="$(run_ctl log "$ID_LAB")"
  check "ctl log exibe prompt trama, mode=labeled e verified_at" \
    "grep -q 'Execute o ticket #12 do repositório lumen/trama' <<< \"\$LOG_LAB\" && grep -q 'mode=labeled' <<< \"\$LOG_LAB\" && grep -q 'verified_at=' <<< \"\$LOG_LAB\" && grep -q 'FAKE_AGY_PWD=$WORKDIR_TRAMA' <<< \"\$LOG_LAB\""
  ST_LAB="$(run_ctl status)"
  check "ctl status registra last_repo=trama e last_mode=labeled" \
    "grep -q 'last_repo=trama' <<< \"\$ST_LAB\" && grep -q 'last_mode=labeled' <<< \"\$ST_LAB\""

  # Teste 3: Fila FIFO (1 rodando + 3 na fila, 4o na fila recusado) + agy-cancel
  OUT_RUN="$(FAKE_SLEEP=2 run_launch tulipa-infra#100 --approved)"
  ID_RUN="$(printf '%s\n' "$OUT_RUN" | sed -n 's/^dispatch_id=//p' | head -n1)"
  sleep 0.3

  OUT_Q1="$(FAKE_SLEEP=0 run_launch trama#101 --labeled)"
  ID_Q1="$(printf '%s\n' "$OUT_Q1" | sed -n 's/^dispatch_id=//p' | head -n1)"
  check "enfileira pos 1 com queued=yes e dispatch_id" \
    "grep -q 'queued=yes' <<< \"\$OUT_Q1\" && grep -q 'position=1' <<< \"\$OUT_Q1\" && [[ -n '$ID_Q1' ]]"

  OUT_Q2="$(FAKE_SLEEP=0 run_launch trama#102 --approved)"
  ID_Q2="$(printf '%s\n' "$OUT_Q2" | sed -n 's/^dispatch_id=//p' | head -n1)"
  check "enfileira pos 2 com queued=yes" \
    "grep -q 'queued=yes' <<< \"\$OUT_Q2\" && grep -q 'position=2' <<< \"\$OUT_Q2\" && [[ -n '$ID_Q2' ]]"

  OUT_Q3="$(FAKE_SLEEP=0 run_launch tulipa-infra#103 --approved)"
  ID_Q3="$(printf '%s\n' "$OUT_Q3" | sed -n 's/^dispatch_id=//p' | head -n1)"
  check "enfileira pos 3 com queued=yes" \
    "grep -q 'queued=yes' <<< \"\$OUT_Q3\" && grep -q 'position=3' <<< \"\$OUT_Q3\" && [[ -n '$ID_Q3' ]]"

  check "recusa 4o item aguardando na fila" "! FAKE_SLEEP=0 run_launch trama#104 --approved >/dev/null 2>&1"

  ST_QUEUE="$(run_ctl status)"
  check "ctl status exibe queue=3 e campos queued_*" \
    "grep -q 'queue=3' <<< \"\$ST_QUEUE\" && grep -q 'queued_id=$ID_Q1' <<< \"\$ST_QUEUE\" && grep -q 'queued_repo=trama' <<< \"\$ST_QUEUE\" && grep -q 'queued_ticket=101' <<< \"\$ST_QUEUE\" && grep -q 'queued_mode=labeled' <<< \"\$ST_QUEUE\""

  check "ctl cancel recusa cancelar despacho em execucao" "! run_ctl cancel '$ID_RUN' >/dev/null 2>&1"
  CANCEL_OUT="$(run_ctl cancel "$ID_Q2")"
  check "ctl cancel remove item da fila e registra no audit log" \
    "grep -q '$ID_Q2' <<< \"\$CANCEL_OUT\" && grep -q 'AGY-CANCEL' '$AUDIT_LOG'"

  # Aguarda drenar fila (ID_RUN + ID_Q1 + ID_Q3)
  for _ in $(seq 1 40); do
    ST_WAIT="$(run_ctl status)"
    if grep -q 'running=no' <<< "$ST_WAIT" && grep -q 'queue=0' <<< "$ST_WAIT"; then
      break
    fi
    sleep 0.25
  done

  ST_DRAINED="$(run_ctl status)"
  check "fila executou em ordem FIFO e ultimo foi ID_Q3 (ID_Q2 cancelado)" \
    "grep -q 'running=no' <<< \"\$ST_DRAINED\" && grep -q 'last_id=$ID_Q3' <<< \"\$ST_DRAINED\" && [ -f '$AGY_LOGS/agy-${ID_Q1}.log' ] && [ ! -f '$AGY_LOGS/agy-${ID_Q2}.log' ]"

  # Teste 4: Kill switch impede fila de andar
  OUT_KS="$(FAKE_SLEEP=2 run_launch tulipa-infra#200 --approved)"
  sleep 0.3
  OUT_KS_Q="$(FAKE_SLEEP=0 run_launch trama#201 --approved)"
  ID_KS_Q="$(printf '%s\n' "$OUT_KS_Q" | sed -n 's/^dispatch_id=//p' | head -n1)"
  touch "$DISABLED_FILE"
  sleep 2.5
  check "com kill switch presente, item na fila nao executa" \
    "[ ! -f '$AGY_LOGS/agy-${ID_KS_Q}.log' ]"
  rm -f "$DISABLED_FILE"

  # Teste 5: Pos-reinicio / queda do worker com fila persistida -> status mostra interrupted sem executar
  ST_INT="$(run_ctl status)"
  check "ctl status mostra fila interrompida quando worker nao esta rodando e ha pendencia" \
    "grep -q 'running=no' <<< \"\$ST_INT\" && grep -q 'queue_state=interrupted' <<< \"\$ST_INT\" && grep -q 'queue=0' <<< \"\$ST_INT\""

  # Limpeza para teste de agy-stop
  rm -f "$STATE_DIR/agy.queue" "$AGY_LOGS/agy-queue.persist"
  OUT_SLOW="$(FAKE_SLEEP=15 run_launch 140 --approved)"
  ID_SLOW="$(printf '%s\n' "$OUT_SLOW" | sed -n 's/^dispatch_id=//p' | head -n1)"
  sleep 0.5
  ST_RUN="$(run_ctl status)"
  check "ctl status mostra despacho em execucao" "grep -q 'running=yes' <<< \"\$ST_RUN\" && grep -q 'id=$ID_SLOW' <<< \"\$ST_RUN\""
  STOP_OUT="$(run_ctl stop)"
  check "ctl stop encerra despacho em execucao" "grep -qiE 'stopped|encerrad' <<< \"\$STOP_OUT\""
  sleep 0.5
  ST_STOP="$(run_ctl status)"
  LOG_SLOW="$(run_ctl log "$ID_SLOW")"
  check "apos agy-stop despacho nao esta mais rodando e log registra parada" \
    "grep -q 'running=no' <<< \"\$ST_STOP\" && grep -qiE 'stopped|agy-stop' <<< \"\$LOG_SLOW\""

  # Mutacoes
  MUT_WRAP="$TMP_ROOT/blau-ops-mut.sh"
  sed '/agy-run)/,/;;/ s/require_agy_mode/# require_agy_mode/' "$WRAPPER" > "$MUT_WRAP"
  chmod +x "$MUT_WRAP"
  if BLAU_OPS_DRY_RUN=1 BLAU_OPS_CONF="$BLAU_DIR/hosts/obizero.conf" BLAU_OPS_LOG="$LOG_FILE" SSH_ORIGINAL_COMMAND="agy-run 140" "$MUT_WRAP" >/dev/null 2>&1; then
    echo "OK: Mutante 1 (remocao de validacao de modo em agy-run) detectavel"
  else
    echo "FALHA MUTANTE 1: agy-run mutado continuou recusando sem modo"
    FAILED=1
  fi
fi

exit "$FAILED"
