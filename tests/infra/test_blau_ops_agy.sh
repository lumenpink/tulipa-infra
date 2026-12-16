#!/usr/bin/env bash
# TESTE: Excecao AGY no blau-ops (launcher, ctl, kill switch, lock e wrapper) (#146)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BLAU_DIR="$REPO_ROOT/shared/blau-ops"
WRAPPER="$BLAU_DIR/blau-ops.sh"
LAUNCH="$BLAU_DIR/blau-agy-launch.sh"
CTL="$BLAU_DIR/blau-agy-ctl.sh"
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

if [ -x "$LAUNCH" ]; then
  check "launcher protege caminhos quando id -u == 0" \
    "grep -qE 'id -u.*-eq 0' '$LAUNCH'"
  check "launcher contem template fixo do prompt e timeout 1800" \
    "grep -q 'Execute o ticket #' '$LAUNCH' && grep -q '1800' '$LAUNCH'"
fi

if [ -x "$PROVISION" ]; then
  check "provisioner instala blau-agy-launch e blau-agy-ctl no obizero" \
    "grep -q 'blau-agy-launch' '$PROVISION' && grep -q 'blau-agy-ctl' '$PROVISION' && grep -q '/var/log/blau-ops' '$PROVISION'"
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
  done

  check "obizero aceita agy-status" "run_wrap obizero 'agy-status'"
  check "obizero recusa agy-status com arg" "! run_wrap obizero 'agy-status extra'"
  check "obizero recusa agy-run sem --approved" "! run_wrap obizero 'agy-run 140'"
  check "obizero recusa agy-run com arg nao numerico" "! run_wrap obizero 'agy-run abc --approved'"
  check "obizero recusa agy-run com arg extra" "! run_wrap obizero 'agy-run 140 141 --approved'"
  check "obizero aceita agy-run valido com --approved" "run_wrap obizero 'agy-run 140 --approved'"
  check "obizero aceita agy-log valido" "run_wrap obizero 'agy-log 20261216T000000Z-140'"
  check "obizero recusa agy-log com traversal" "! run_wrap obizero 'agy-log ../etc/passwd'"
  check "obizero recusa agy-log sem id" "! run_wrap obizero 'agy-log'"
  check "obizero aceita agy-stop" "run_wrap obizero 'agy-stop'"
fi

if [ -x "$LAUNCH" ] && [ -x "$CTL" ]; then
  STATE_DIR="$TMP_ROOT/state"
  AGY_LOGS="$TMP_ROOT/agy-logs"
  DISABLED_FILE="$TMP_ROOT/agy.disabled"
  AUDIT_LOG="$TMP_ROOT/audit.log"
  WORKDIR="$TMP_ROOT/workdir"
  mkdir -p "$STATE_DIR" "$AGY_LOGS" "$WORKDIR"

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
    BLAU_AGY_WORKDIR="$WORKDIR" \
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
  check "launcher recusa 2 argumentos" "! run_launch 146 147 >/dev/null 2>&1"
  check "launcher recusa argumento nao numerico" "! run_launch abc >/dev/null 2>&1"

  touch "$DISABLED_FILE"
  check "launcher recusa quando kill switch esta presente" "! run_launch 146 >/dev/null 2>&1"
  ST_DIS="$(run_ctl status)"
  check "ctl status mostra desabilitado com kill switch" "grep -qiE 'disabled|desabilitad' <<< \"\$ST_DIS\""
  rm -f "$DISABLED_FILE"

  # Teste de execucao rapida + transcricao + ctl log
  OUT_FAST="$(FAKE_SLEEP=0 run_launch 146)"
  ID_FAST="$(printf '%s\n' "$OUT_FAST" | sed -n 's/^dispatch_id=//p' | head -n1)"
  check "launcher retorna dispatch_id valido" "[[ '$ID_FAST' =~ ^[0-9]{8}T[0-9]{6}Z-146$ ]]"
  sleep 1
  LOG_OUT="$(run_ctl log "$ID_FAST")"
  check "ctl log exibe prompt fixo e saida do runner" \
    "grep -q 'Execute o ticket #146' <<< \"\$LOG_OUT\" && grep -q 'FAKE_AGY_DONE' <<< \"\$LOG_OUT\""
  ST_FAST="$(run_ctl status)"
  check "ctl status registra ultimo despacho apos termino" \
    "grep -q 'last_id=$ID_FAST' <<< \"\$ST_FAST\" && grep -q 'last_exit=0' <<< \"\$ST_FAST\""

  # Teste de lock (concorrencia=1) e agy-stop
  OUT_SLOW="$(FAKE_SLEEP=15 run_launch 140)"
  ID_SLOW="$(printf '%s\n' "$OUT_SLOW" | sed -n 's/^dispatch_id=//p' | head -n1)"
  sleep 0.5
  check "segundo despacho simultaneo e recusado pelo lock" "! FAKE_SLEEP=0 run_launch 141 >/dev/null 2>&1"
  ST_RUN="$(run_ctl status)"
  check "ctl status mostra despacho em execucao" "grep -q 'running=yes' <<< \"\$ST_RUN\" && grep -q 'id=$ID_SLOW' <<< \"\$ST_RUN\""
  STOP_OUT="$(run_ctl stop)"
  check "ctl stop encerra despacho em execucao" "grep -qiE 'stopped|encerrad' <<< \"\$STOP_OUT\""
  sleep 0.5
  ST_STOP="$(run_ctl status)"
  LOG_SLOW="$(run_ctl log "$ID_SLOW")"
  check "apos agy-stop despacho nao esta mais rodando e log registra parada" \
    "grep -q 'running=no' <<< \"\$ST_STOP\" && grep -qiE 'stopped|agy-stop' <<< \"\$LOG_SLOW\""

  # Mutacao: simular remocao de require_approved no wrapper para agy-run
  MUT_WRAP="$TMP_ROOT/blau-ops-mut.sh"
  sed '/agy-run)/,/;;/ s/require_approved/# require_approved/' "$WRAPPER" > "$MUT_WRAP"
  chmod +x "$MUT_WRAP"
  if BLAU_OPS_DRY_RUN=1 BLAU_OPS_CONF="$BLAU_DIR/hosts/obizero.conf" BLAU_OPS_LOG="$LOG_FILE" SSH_ORIGINAL_COMMAND="agy-run 140" "$MUT_WRAP" >/dev/null 2>&1; then
    echo "OK: Mutante 1 (remocao de require_approved em agy-run) detectavel"
  else
    echo "FALHA MUTANTE 1: agy-run mutado continuou recusando sem --approved"
    FAILED=1
  fi
fi

exit "$FAILED"
