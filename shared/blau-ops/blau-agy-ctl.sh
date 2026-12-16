#!/usr/bin/env bash
# Helper root-owned para inspecao de status, leitura de logs e parada da AGY (#146)
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
    STATE_DIR="/run/blau-ops"
    LOG_DIR="/var/log/blau-ops"
    DISABLED_FILE="/etc/blau-ops/agy.disabled"
    AUDIT_LOG="/var/log/blau-ops.log"
else
    STATE_DIR="${BLAU_AGY_STATE_DIR:-/run/blau-ops}"
    LOG_DIR="${BLAU_AGY_LOG_DIR:-/var/log/blau-ops}"
    DISABLED_FILE="${BLAU_AGY_DISABLED_FILE:-/etc/blau-ops/agy.disabled}"
    AUDIT_LOG="${BLAU_AGY_AUDIT_LOG:-/var/log/blau-ops.log}"
fi

SUB="${1:-}"
STATE_FILE="$STATE_DIR/agy.state"
PID_FILE="$STATE_DIR/agy.pid"
LAST_FILE="$STATE_DIR/agy.last"

is_running() {
    if [ -f "$PID_FILE" ]; then
        local pid
        pid="$(cat "$PID_FILE" 2>/dev/null || true)"
        if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
            return 0
        fi
    fi
    return 1
}

case "$SUB" in
    status)
        if [ -e "$DISABLED_FILE" ]; then
            echo "enabled=no (disabled via kill switch $DISABLED_FILE)"
        else
            echo "enabled=yes"
        fi
        if is_running && [ -f "$STATE_FILE" ]; then
            cat "$STATE_FILE"
        else
            echo "running=no"
        fi
        if [ -f "$LAST_FILE" ]; then
            cat "$LAST_FILE"
        else
            echo "last_id=none"
        fi
        ;;
    log)
        ID="${2:-}"
        if [[ ! "$ID" =~ ^[A-Za-z0-9_-]+$ ]]; then
            echo "RECUSADO: id de despacho invalido: $ID" >&2
            exit 2
        fi
        LOG_PATH="$LOG_DIR/agy-${ID}.log"
        if [ ! -f "$LOG_PATH" ]; then
            echo "RECUSADO: log nao encontrado para id: $ID" >&2
            exit 1
        fi
        tail -n 200 "$LOG_PATH"
        ;;
    stop)
        if ! is_running; then
            rm -f "$STATE_FILE" "$PID_FILE"
            echo "nenhum despacho AGY em execucao"
            exit 0
        fi
        PID="$(cat "$PID_FILE")"
        ID="unknown"
        TICKET="unknown"
        STARTED_AT="unknown"
        if [ -f "$STATE_FILE" ]; then
            # shellcheck disable=SC1090
            source "$STATE_FILE" || true
            ID="${id:-unknown}"
            TICKET="${ticket:-unknown}"
            STARTED_AT="${started_at:-unknown}"
        fi
        LOG_PATH="$LOG_DIR/agy-${ID}.log"
        ENDED_AT="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"

        kill -TERM -"$PID" 2>/dev/null || kill -TERM "$PID" 2>/dev/null || true
        for _ in 1 2 3 4 5 6; do
            kill -0 "$PID" 2>/dev/null || break
            sleep 0.5
        done
        if kill -0 "$PID" 2>/dev/null; then
            kill -KILL -"$PID" 2>/dev/null || kill -KILL "$PID" 2>/dev/null || true
        fi

        if [ -f "$LOG_PATH" ]; then
            printf '%s [AGY] stopped by agy-stop dispatch_id=%s ticket=%s\n' \
                "$ENDED_AT" "$ID" "$TICKET" >> "$LOG_PATH"
        fi
        cat > "$LAST_FILE" <<EOF
last_id=$ID
last_ticket=$TICKET
last_started=$STARTED_AT
last_ended=$ENDED_AT
last_exit=143
EOF
        chmod 640 "$LAST_FILE" 2>/dev/null || true
        rm -f "$STATE_FILE" "$PID_FILE"
        printf '%s [obizero] [AGY-STOP] id=%s ticket=%s\n' \
            "$ENDED_AT" "$ID" "$TICKET" >> "$AUDIT_LOG" 2>/dev/null || true
        echo "stopped id=$ID ticket=$TICKET"
        ;;
    *)
        echo "RECUSADO: uso: blau-agy-ctl <status|log|stop>" >&2
        exit 2
        ;;
esac
