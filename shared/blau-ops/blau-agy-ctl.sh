#!/usr/bin/env bash
# Helper root-owned para inspecao de status, leitura de logs, cancelamento e parada da AGY (#146, #149)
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
QUEUE_LOCK="$STATE_DIR/agy-queue.lock"
QUEUE_FILE="$STATE_DIR/agy.queue"
PERSIST_QUEUE_FILE="$LOG_DIR/agy-queue.persist"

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

count_nonempty_lines() {
    local f="$1"
    if [ -s "$f" ]; then
        local n
        n="$(grep -cve '^[[:space:]]*$' "$f" 2>/dev/null || true)"
        echo "${n:-0}"
    else
        echo 0
    fi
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
            if [ -f "$QUEUE_FILE" ]; then
                mkdir -p "$STATE_DIR"
                exec 8>"$QUEUE_LOCK"
                flock 8
                q_count="$(count_nonempty_lines "$QUEUE_FILE")"
                echo "queue_state=active"
                echo "queue=$q_count"
                while IFS='|' read -r q_id q_repo q_ticket q_mode _ _; do
                    [ -n "$q_id" ] || continue
                    echo "queued_id=$q_id"
                    echo "queued_repo=$q_repo"
                    echo "queued_ticket=$q_ticket"
                    echo "queued_mode=$q_mode"
                done < "$QUEUE_FILE"
                exec 8>&-
            else
                echo "queue_state=active"
                echo "queue=0"
            fi
        else
            echo "running=no"
            q_lost=0
            if [ -s "$QUEUE_FILE" ]; then
                q_lost="$(count_nonempty_lines "$QUEUE_FILE")"
            elif [ -s "$PERSIST_QUEUE_FILE" ]; then
                q_lost="$(count_nonempty_lines "$PERSIST_QUEUE_FILE")"
            fi
            if [ "$q_lost" -gt 0 ]; then
                echo "queue_state=interrupted"
                echo "queue=0"
                echo "interrupted_queue=$q_lost"
            else
                echo "queue_state=empty"
                echo "queue=0"
            fi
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
    cancel)
        ID="${2:-}"
        if [[ ! "$ID" =~ ^[A-Za-z0-9_-]+$ ]]; then
            echo "RECUSADO: id de despacho invalido: $ID" >&2
            exit 2
        fi
        mkdir -p "$STATE_DIR"
        exec 8>"$QUEUE_LOCK"
        flock 8
        if is_running && [ -f "$STATE_FILE" ]; then
            # shellcheck disable=SC1090
            source "$STATE_FILE" || true
            if [ "${id:-}" = "$ID" ]; then
                exec 8>&-
                echo "RECUSADO: despacho em execucao nao pode ser cancelado por agy-cancel; use agy-stop: $ID" >&2
                exit 1
            fi
        fi
        if [ ! -s "$QUEUE_FILE" ] || ! grep -q "^${ID}|" "$QUEUE_FILE"; then
            exec 8>&-
            echo "RECUSADO: despacho nao encontrado na fila: $ID" >&2
            exit 1
        fi
        MATCH_LINE="$(grep "^${ID}|" "$QUEUE_FILE" | head -n 1)"
        IFS='|' read -r _ Q_REPO Q_TICKET _ _ _ <<< "$MATCH_LINE"
        grep -v "^${ID}|" "$QUEUE_FILE" > "${QUEUE_FILE}.tmp" || true
        mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"
        chmod 640 "$QUEUE_FILE" 2>/dev/null || true
        if [ -s "$QUEUE_FILE" ]; then
            cp -f "$QUEUE_FILE" "$PERSIST_QUEUE_FILE"
            chmod 640 "$PERSIST_QUEUE_FILE" 2>/dev/null || true
        else
            rm -f "$PERSIST_QUEUE_FILE"
        fi
        exec 8>&-
        CANCELED_AT="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
        printf '%s [obizero] [AGY-CANCEL] id=%s repo=%s ticket=%s\n' \
            "$CANCELED_AT" "$ID" "$Q_REPO" "$Q_TICKET" >> "$AUDIT_LOG" 2>/dev/null || true
        echo "canceled id=$ID repo=$Q_REPO ticket=$Q_TICKET"
        ;;
    stop)
        if ! is_running; then
            rm -f "$STATE_FILE" "$PID_FILE"
            echo "nenhum despacho AGY em execucao"
            exit 0
        fi
        PID="$(cat "$PID_FILE")"
        ID="unknown"
        REPO="unknown"
        TICKET="unknown"
        MODE="unknown"
        STARTED_AT="unknown"
        if [ -f "$STATE_FILE" ]; then
            # shellcheck disable=SC1090
            source "$STATE_FILE" || true
            ID="${id:-unknown}"
            REPO="${repo:-unknown}"
            TICKET="${ticket:-unknown}"
            MODE="${mode:-unknown}"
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
            printf '%s [AGY] stopped by agy-stop dispatch_id=%s mode=%s repo=%s ticket=%s\n' \
                "$ENDED_AT" "$ID" "$MODE" "$REPO" "$TICKET" >> "$LOG_PATH"
        fi
        cat > "$LAST_FILE" <<EOF
last_id=$ID
last_repo=$REPO
last_ticket=$TICKET
last_mode=$MODE
last_started=$STARTED_AT
last_ended=$ENDED_AT
last_exit=143
EOF
        chmod 640 "$LAST_FILE" 2>/dev/null || true
        rm -f "$STATE_FILE" "$PID_FILE"
        printf '%s [obizero] [AGY-STOP] id=%s mode=%s repo=%s ticket=%s\n' \
            "$ENDED_AT" "$ID" "$MODE" "$REPO" "$TICKET" >> "$AUDIT_LOG" 2>/dev/null || true
        echo "stopped id=$ID repo=$REPO ticket=$TICKET"
        ;;
    *)
        echo "RECUSADO: uso: blau-agy-ctl <status|log|cancel|stop>" >&2
        exit 2
        ;;
esac
