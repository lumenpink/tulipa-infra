#!/usr/bin/env bash
# Launcher root-owned para despacho controlado da AGY por numero de ticket (#146)
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
    STATE_DIR="/run/blau-ops"
    LOG_DIR="/var/log/blau-ops"
    DISABLED_FILE="/etc/blau-ops/agy.disabled"
    AUDIT_LOG="/var/log/blau-ops.log"
    WORKDIR="/home/lumen/src/tulipa-infra"
    AGY_BIN="/home/lumen/.local/bin/agy"
    RUNNER_MODE="runuser"
else
    STATE_DIR="${BLAU_AGY_STATE_DIR:-/run/blau-ops}"
    LOG_DIR="${BLAU_AGY_LOG_DIR:-/var/log/blau-ops}"
    DISABLED_FILE="${BLAU_AGY_DISABLED_FILE:-/etc/blau-ops/agy.disabled}"
    AUDIT_LOG="${BLAU_AGY_AUDIT_LOG:-/var/log/blau-ops.log}"
    WORKDIR="${BLAU_AGY_WORKDIR:-/home/lumen/src/tulipa-infra}"
    AGY_BIN="${BLAU_AGY_RUNNER:-/home/lumen/.local/bin/agy}"
    RUNNER_MODE="direct"
fi

if [ "$#" -ne 1 ]; then
    echo "RECUSADO: uso: blau-agy-launch <ticket>" >&2
    exit 2
fi

TICKET="$1"
if [[ ! "$TICKET" =~ ^[0-9]+$ ]] || [ "$TICKET" -le 0 ]; then
    echo "RECUSADO: numero de ticket invalido: $TICKET" >&2
    exit 2
fi

if [ -e "$DISABLED_FILE" ]; then
    echo "RECUSADO: excecao AGY desabilitada (kill switch presente)" >&2
    exit 1
fi

if [ ! -d "$WORKDIR" ]; then
    echo "RECUSADO: diretorio de trabalho ausente: $WORKDIR" >&2
    exit 1
fi

if [ ! -x "$AGY_BIN" ]; then
    echo "RECUSADO: CLI da AGY ausente ou nao executavel: $AGY_BIN" >&2
    exit 1
fi

mkdir -p "$STATE_DIR" "$LOG_DIR"
if [ "$(id -u)" -eq 0 ]; then
    chmod 755 "$STATE_DIR"
    chmod 750 "$LOG_DIR"
fi

LOCK_FILE="$STATE_DIR/agy.lock"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    echo "RECUSADO: ja existe despacho AGY em execucao" >&2
    exit 1
fi

STARTED_AT="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
DISPATCH_ID="$(date -u +'%Y%m%dT%H%M%SZ')-${TICKET}"
LOG_PATH="$LOG_DIR/agy-${DISPATCH_ID}.log"
if [ -e "$LOG_PATH" ]; then
    DISPATCH_ID="${DISPATCH_ID}-$$"
    LOG_PATH="$LOG_DIR/agy-${DISPATCH_ID}.log"
fi

touch "$LOG_PATH"
chmod 640 "$LOG_PATH"

STATE_FILE="$STATE_DIR/agy.state"
PID_FILE="$STATE_DIR/agy.pid"
LAST_FILE="$STATE_DIR/agy.last"

cat > "$STATE_FILE" <<EOF
running=yes
id=$DISPATCH_ID
ticket=$TICKET
started_at=$STARTED_AT
EOF
chmod 640 "$STATE_FILE"

PROMPT="Execute o ticket #${TICKET} do repositório lumen/tulipa-infra na Gambi (gambi.2lp.in).
Siga a especificação do ticket ao pé da letra, sem ampliar o escopo.
Ao concluir, poste no ticket o laudo do que foi feito, com as provas.
Se algo estiver ambíguo ou fora do especificado, pare e comente a dúvida no ticket em vez de improvisar."

printf '%s [AGY] dispatch_id=%s ticket=%s started_at=%s workdir=%s\n' \
    "$STARTED_AT" "$DISPATCH_ID" "$TICKET" "$STARTED_AT" "$WORKDIR" >> "$LOG_PATH"

printf '%s [obizero] [AGY-START] id=%s ticket=%s\n' \
    "$STARTED_AT" "$DISPATCH_ID" "$TICKET" >> "$AUDIT_LOG" 2>/dev/null || true

rm -f "$PID_FILE"
setsid bash -c '
set -u
DISPATCH_ID="$1"
TICKET="$2"
STARTED_AT="$3"
WORKDIR="$4"
AGY_BIN="$5"
RUNNER_MODE="$6"
PROMPT="$7"
LOG_PATH="$8"
STATE_FILE="$9"
PID_FILE="${10}"
LAST_FILE="${11}"
AUDIT_LOG="${12}"

printf "%s\n" "$$" > "$PID_FILE"
chmod 640 "$PID_FILE" 2>/dev/null || true

rc=0
cd "$WORKDIR" || exit 1
if [ "$RUNNER_MODE" = "runuser" ]; then
    timeout -k 15 1800 \
        runuser -u lumen -- \
        env -i \
        HOME=/home/lumen \
        USER=lumen \
        LOGNAME=lumen \
        PATH="/home/lumen/.gemini/antigravity-cli/bin:/home/lumen/.local/bin:/home/lumen/.cargo/bin:/usr/local/bin:/usr/bin:/bin" \
        "$AGY_BIN" --mode auto --print-timeout 1800s --print="$PROMPT" </dev/null || rc=$?
else
    timeout -k 15 1800 \
        "$AGY_BIN" --mode auto --print-timeout 1800s --print="$PROMPT" </dev/null || rc=$?
fi

ENDED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf "%s [AGY] dispatch_id=%s ticket=%s ended_at=%s exit_code=%s\n" \
    "$ENDED_AT" "$DISPATCH_ID" "$TICKET" "$ENDED_AT" "$rc" >> "$LOG_PATH"
cat > "$LAST_FILE" <<EOL
last_id=$DISPATCH_ID
last_ticket=$TICKET
last_started=$STARTED_AT
last_ended=$ENDED_AT
last_exit=$rc
EOL
chmod 640 "$LAST_FILE" 2>/dev/null || true
rm -f "$STATE_FILE" "$PID_FILE"
printf "%s [obizero] [AGY-END] id=%s ticket=%s exit_code=%s\n" \
    "$ENDED_AT" "$DISPATCH_ID" "$TICKET" "$rc" >> "$AUDIT_LOG" 2>/dev/null || true
' _ \
    "$DISPATCH_ID" "$TICKET" "$STARTED_AT" "$WORKDIR" "$AGY_BIN" "$RUNNER_MODE" \
    "$PROMPT" "$LOG_PATH" "$STATE_FILE" "$PID_FILE" "$LAST_FILE" "$AUDIT_LOG" \
    </dev/null >>"$LOG_PATH" 2>&1 9>&9 &

for _ in $(seq 1 40); do
    [ -s "$PID_FILE" ] || [ ! -f "$STATE_FILE" ] && break
    sleep 0.05
done

exec 9>&-

printf 'dispatch_id=%s\nticket=%s\nstarted_at=%s\n' "$DISPATCH_ID" "$TICKET" "$STARTED_AT"
