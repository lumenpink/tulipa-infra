#!/usr/bin/env bash
# Launcher root-owned para despacho controlado da AGY por repo e ticket (#146, #149)
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
    STATE_DIR="/run/blau-ops"
    LOG_DIR="/var/log/blau-ops"
    DISABLED_FILE="/etc/blau-ops/agy.disabled"
    AUDIT_LOG="/var/log/blau-ops.log"
    REPOS_CONF="/etc/blau-ops/agy-repos.conf"
    AGY_BIN="/home/lumen/.local/bin/agy"
    RUNNER_MODE="runuser"
else
    STATE_DIR="${BLAU_AGY_STATE_DIR:-/run/blau-ops}"
    LOG_DIR="${BLAU_AGY_LOG_DIR:-/var/log/blau-ops}"
    DISABLED_FILE="${BLAU_AGY_DISABLED_FILE:-/etc/blau-ops/agy.disabled}"
    AUDIT_LOG="${BLAU_AGY_AUDIT_LOG:-/var/log/blau-ops.log}"
    REPOS_CONF="${BLAU_AGY_REPOS_CONF:-/etc/blau-ops/agy-repos.conf}"
    AGY_BIN="${BLAU_AGY_RUNNER:-/home/lumen/.local/bin/agy}"
    RUNNER_MODE="direct"
fi

MAX_QUEUE=3

APPROVED=0
LABELED=0
POSITIONAL=()
for arg in "$@"; do
    case "$arg" in
        --approved) APPROVED=1 ;;
        --labeled) LABELED=1 ;;
        -*)
            echo "RECUSADO: flag nao permitida: $arg" >&2
            exit 2
            ;;
        *)
            POSITIONAL+=("$arg")
            ;;
    esac
done

if [ "${#POSITIONAL[@]}" -ne 1 ]; then
    echo "RECUSADO: uso: blau-agy-launch [<repo>#]<ticket> <--approved|--labeled>" >&2
    exit 2
fi

if [ "$APPROVED" -eq 1 ] && [ "$LABELED" -eq 1 ]; then
    echo "RECUSADO: modos --approved e --labeled sao mutuamente exclusivos" >&2
    exit 2
fi

if [ "$APPROVED" -ne 1 ] && [ "$LABELED" -ne 1 ]; then
    echo "RECUSADO: despacho exige exatamente --approved ou --labeled" >&2
    exit 2
fi

MODE="approved"
[ "$LABELED" -eq 1 ] && MODE="labeled"

TARGET="${POSITIONAL[0]}"
if [[ "$TARGET" == *#* ]]; then
    REPO="${TARGET%%#*}"
    TICKET="${TARGET#*#}"
    if [[ ! "$REPO" =~ ^[a-zA-Z0-9._-]+$ ]]; then
        echo "RECUSADO: nome de repositorio invalido: $REPO" >&2
        exit 2
    fi
else
    REPO="tulipa-infra"
    TICKET="$TARGET"
fi

if [[ ! "$TICKET" =~ ^[0-9]+$ ]] || [ "$TICKET" -le 0 ]; then
    echo "RECUSADO: numero de ticket invalido: $TICKET" >&2
    exit 2
fi

if [ -e "$DISABLED_FILE" ]; then
    echo "RECUSADO: excecao AGY desabilitada (kill switch presente)" >&2
    exit 1
fi

if [ ! -f "$REPOS_CONF" ]; then
    echo "RECUSADO: mapa de repositorios ausente: $REPOS_CONF" >&2
    exit 1
fi

WORKDIR=""
while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [ -n "$line" ] || continue
    key="${line%%=*}"
    val="${line#*=}"
    if [ "$key" = "$REPO" ]; then
        WORKDIR="$val"
        break
    fi
done < "$REPOS_CONF"

if [ -z "$WORKDIR" ]; then
    echo "RECUSADO: repositorio fora do mapa autorizado: $REPO" >&2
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
QUEUE_LOCK="$STATE_DIR/agy-queue.lock"
QUEUE_FILE="$STATE_DIR/agy.queue"
PERSIST_QUEUE_FILE="$LOG_DIR/agy-queue.persist"
STATE_FILE="$STATE_DIR/agy.state"
PID_FILE="$STATE_DIR/agy.pid"
LAST_FILE="$STATE_DIR/agy.last"

sync_queue_persist() {
    if [ -s "$QUEUE_FILE" ]; then
        cp -f "$QUEUE_FILE" "$PERSIST_QUEUE_FILE"
        chmod 640 "$PERSIST_QUEUE_FILE" 2>/dev/null || true
    else
        rm -f "$PERSIST_QUEUE_FILE"
    fi
}

make_dispatch_id() {
    local safe_repo base candidate seq=1
    safe_repo="${REPO//./_}"
    base="$(date -u +'%Y%m%dT%H%M%SZ')-${safe_repo}-${TICKET}"
    candidate="$base"
    while [ -e "$LOG_DIR/agy-${candidate}.log" ] || { [ -f "$QUEUE_FILE" ] && grep -q "^${candidate}|" "$QUEUE_FILE"; }; do
        candidate="${base}-${seq}"
        seq=$((seq + 1))
    done
    printf '%s' "$candidate"
}

NOW_UTC="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
VERIFIED_AT=""
[ "$MODE" = "labeled" ] && VERIFIED_AT="$NOW_UTC"

exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    exec 8>"$QUEUE_LOCK"
    flock 8
    if ! flock -n 9; then
        q_count=0
        if [ -s "$QUEUE_FILE" ]; then
            q_count="$(grep -cve '^[[:space:]]*$' "$QUEUE_FILE" 2>/dev/null || true)"
            q_count="${q_count:-0}"
        fi
        if [ "$q_count" -ge "$MAX_QUEUE" ]; then
            exec 8>&-
            echo "RECUSADO: fila AGY cheia (maximo $MAX_QUEUE aguardando)" >&2
            exit 1
        fi
        DISPATCH_ID="$(make_dispatch_id)"
        printf '%s|%s|%s|%s|%s|%s\n' \
            "$DISPATCH_ID" "$REPO" "$TICKET" "$MODE" "$WORKDIR" "$NOW_UTC" >> "$QUEUE_FILE"
        chmod 640 "$QUEUE_FILE" 2>/dev/null || true
        sync_queue_persist
        POS=$((q_count + 1))
        printf '%s [obizero] [AGY-QUEUE] id=%s pos=%s mode=%s repo=%s ticket=%s\n' \
            "$NOW_UTC" "$DISPATCH_ID" "$POS" "$MODE" "$REPO" "$TICKET" >> "$AUDIT_LOG" 2>/dev/null || true
        exec 8>&-
        printf 'queued=yes\nposition=%s\ndispatch_id=%s\nrepo=%s\nticket=%s\nmode=%s\n' \
            "$POS" "$DISPATCH_ID" "$REPO" "$TICKET" "$MODE"
        exit 0
    fi
    exec 8>&-
fi

# Lock principal adquirido: limpa eventual fila interrompida anterior
exec 8>"$QUEUE_LOCK"
flock 8
: > "$QUEUE_FILE"
rm -f "$PERSIST_QUEUE_FILE"
exec 8>&-

DISPATCH_ID="$(make_dispatch_id)"
LOG_PATH="$LOG_DIR/agy-${DISPATCH_ID}.log"
touch "$LOG_PATH"
chmod 640 "$LOG_PATH"

cat > "$STATE_FILE" <<EOF
running=yes
id=$DISPATCH_ID
repo=$REPO
ticket=$TICKET
mode=$MODE
started_at=$NOW_UTC
EOF
chmod 640 "$STATE_FILE"

rm -f "$PID_FILE"
setsid bash -c '
set -u
DISPATCH_ID="$1"
REPO="$2"
TICKET="$3"
MODE="$4"
WORKDIR="$5"
STARTED_AT="$6"
VERIFIED_AT="$7"
AGY_BIN="$8"
RUNNER_MODE="$9"
STATE_DIR="${10}"
LOG_DIR="${11}"
DISABLED_FILE="${12}"
AUDIT_LOG="${13}"

QUEUE_LOCK="$STATE_DIR/agy-queue.lock"
QUEUE_FILE="$STATE_DIR/agy.queue"
PERSIST_QUEUE_FILE="$LOG_DIR/agy-queue.persist"
STATE_FILE="$STATE_DIR/agy.state"
PID_FILE="$STATE_DIR/agy.pid"
LAST_FILE="$STATE_DIR/agy.last"

printf "%s\n" "$$" > "$PID_FILE"
chmod 640 "$PID_FILE" 2>/dev/null || true

run_one() {
    local d_id="$1" d_repo="$2" d_ticket="$3" d_mode="$4" d_workdir="$5" d_started="$6" d_verified="$7"
    local log_path="$LOG_DIR/agy-${d_id}.log"
    local prompt rc ended_at

    touch "$log_path"
    chmod 640 "$log_path" 2>/dev/null || true

    cat > "$STATE_FILE" <<EOF
running=yes
id=$d_id
repo=$d_repo
ticket=$d_ticket
mode=$d_mode
started_at=$d_started
EOF
    chmod 640 "$STATE_FILE" 2>/dev/null || true

    if [ "$d_mode" = "labeled" ]; then
        printf "%s [AGY] dispatch_id=%s mode=%s repo=%s ticket=%s verified_at=%s started_at=%s workdir=%s\n" \
            "$d_started" "$d_id" "$d_mode" "$d_repo" "$d_ticket" "$d_verified" "$d_started" "$d_workdir" >> "$log_path"
        printf "%s [obizero] [AGY-START] id=%s mode=%s repo=%s ticket=%s verified_at=%s\n" \
            "$d_started" "$d_id" "$d_mode" "$d_repo" "$d_ticket" "$d_verified" >> "$AUDIT_LOG" 2>/dev/null || true
    else
        printf "%s [AGY] dispatch_id=%s mode=%s repo=%s ticket=%s started_at=%s workdir=%s\n" \
            "$d_started" "$d_id" "$d_mode" "$d_repo" "$d_ticket" "$d_started" "$d_workdir" >> "$log_path"
        printf "%s [obizero] [AGY-START] id=%s mode=%s repo=%s ticket=%s\n" \
            "$d_started" "$d_id" "$d_mode" "$d_repo" "$d_ticket" >> "$AUDIT_LOG" 2>/dev/null || true
    fi

    prompt="Execute o ticket #${d_ticket} do repositório lumen/${d_repo} na Gambi (gambi.2lp.in).
Siga a especificação do ticket ao pé da letra, sem ampliar o escopo.
Ao concluir, poste no ticket o laudo do que foi feito, com as provas.
Se algo estiver ambíguo ou fora do especificado, pare e comente a dúvida no ticket em vez de improvisar."

    rc=0
    if cd "$d_workdir"; then
        if [ "$RUNNER_MODE" = "runuser" ]; then
            timeout -k 15 1800 \
                runuser -u lumen -- \
                env -i \
                HOME=/home/lumen \
                USER=lumen \
                LOGNAME=lumen \
                PATH="/home/lumen/.gemini/antigravity-cli/bin:/home/lumen/.local/bin:/home/lumen/.cargo/bin:/usr/local/bin:/usr/bin:/bin" \
                "$AGY_BIN" --mode auto --print-timeout 1800s --print="$prompt" </dev/null >>"$log_path" 2>&1 || rc=$?
        else
            timeout -k 15 1800 \
                "$AGY_BIN" --mode auto --print-timeout 1800s --print="$prompt" </dev/null >>"$log_path" 2>&1 || rc=$?
        fi
    else
        rc=1
    fi

    ended_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf "%s [AGY] dispatch_id=%s mode=%s repo=%s ticket=%s ended_at=%s exit_code=%s\n" \
        "$ended_at" "$d_id" "$d_mode" "$d_repo" "$d_ticket" "$ended_at" "$rc" >> "$log_path"

    cat > "$LAST_FILE" <<EOL
last_id=$d_id
last_repo=$d_repo
last_ticket=$d_ticket
last_mode=$d_mode
last_started=$d_started
last_ended=$ended_at
last_exit=$rc
EOL
    chmod 640 "$LAST_FILE" 2>/dev/null || true
    printf "%s [obizero] [AGY-END] id=%s mode=%s repo=%s ticket=%s exit_code=%s\n" \
        "$ended_at" "$d_id" "$d_mode" "$d_repo" "$d_ticket" "$rc" >> "$AUDIT_LOG" 2>/dev/null || true
}

while true; do
    run_one "$DISPATCH_ID" "$REPO" "$TICKET" "$MODE" "$WORKDIR" "$STARTED_AT" "$VERIFIED_AT"

    exec 8>"$QUEUE_LOCK"
    flock 8
    if [ -e "$DISABLED_FILE" ]; then
        if [ -s "$QUEUE_FILE" ]; then
            printf "%s [obizero] [AGY-QUEUE-PAUSED] reason=kill_switch\n" \
                "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$AUDIT_LOG" 2>/dev/null || true
        fi
        exec 8>&-
        break
    fi

    if [ -s "$QUEUE_FILE" ]; then
        next_line="$(head -n 1 "$QUEUE_FILE")"
        tail -n +2 "$QUEUE_FILE" > "${QUEUE_FILE}.tmp"
        mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"
        chmod 640 "$QUEUE_FILE" 2>/dev/null || true
        if [ -s "$QUEUE_FILE" ]; then
            cp -f "$QUEUE_FILE" "$PERSIST_QUEUE_FILE"
            chmod 640 "$PERSIST_QUEUE_FILE" 2>/dev/null || true
        else
            rm -f "$PERSIST_QUEUE_FILE"
        fi
        exec 8>&-

        IFS="|" read -r DISPATCH_ID REPO TICKET MODE WORKDIR q_enqueued <<< "$next_line"
        STARTED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        if [ "$MODE" = "labeled" ]; then
            VERIFIED_AT="$q_enqueued"
        else
            VERIFIED_AT=""
        fi
    else
        rm -f "$QUEUE_FILE" "$PERSIST_QUEUE_FILE"
        exec 8>&-
        break
    fi
done

rm -f "$STATE_FILE" "$PID_FILE"
' _ \
    "$DISPATCH_ID" "$REPO" "$TICKET" "$MODE" "$WORKDIR" "$NOW_UTC" "$VERIFIED_AT" \
    "$AGY_BIN" "$RUNNER_MODE" "$STATE_DIR" "$LOG_DIR" "$DISABLED_FILE" "$AUDIT_LOG" \
    </dev/null >/dev/null 2>&1 9>&9 &

for _ in $(seq 1 40); do
    [ -s "$PID_FILE" ] || [ ! -f "$STATE_FILE" ] && break
    sleep 0.05
done

exec 9>&-

printf 'queued=no\ndispatch_id=%s\nrepo=%s\nticket=%s\nmode=%s\nstarted_at=%s\n' \
    "$DISPATCH_ID" "$REPO" "$TICKET" "$MODE" "$NOW_UTC"
