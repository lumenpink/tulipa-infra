#!/usr/bin/env bash
# Wrapper SSH restrito da Blau para os obis (#123)
set -euo pipefail

CONF_FILE="${BLAU_OPS_CONF:-/etc/blau-ops/host.conf}"
LOG_FILE="${BLAU_OPS_LOG:-/var/log/blau-ops.log}"
DRY_RUN="${BLAU_OPS_DRY_RUN:-0}"

if [ ! -f "$CONF_FILE" ]; then
    echo "Configuracao ausente: $CONF_FILE" >&2
    exit 1
fi
# shellcheck disable=SC1090
source "$CONF_FILE"

RAW_CMD="${SSH_ORIGINAL_COMMAND:-}"

audit_log() {
    local level="$1"
    local msg="$2"
    local line
    line="$(date -u +'%Y-%m-%dT%H:%M:%SZ') [$NODE_NAME] [$level] $msg"
    printf '%s\n' "$line" >> "$LOG_FILE" 2>/dev/null || true
    if command -v logger >/dev/null 2>&1; then
        logger -t blau-ops "[$NODE_NAME] [$level] $msg" 2>/dev/null || true
    fi
}

deny() {
    audit_log "DENY" "cmd='$RAW_CMD' reason='$1'"
    echo "RECUSADO: $1" >&2
    exit 1
}

in_csv() {
    local needle="$1"
    local haystack="${2:-}"
    local item
    IFS=',' read -ra ITEMS <<< "$haystack"
    for item in "${ITEMS[@]}"; do
        if [ "$item" = "$needle" ]; then
            return 0
        fi
    done
    return 1
}

run_priv() {
    if [ "$DRY_RUN" = "1" ]; then
        echo "[DRY-RUN] $*"
        return 0
    fi
    sudo -n "$@"
}

if [ -z "$RAW_CMD" ]; then
    deny "shell interativo nao permitido; informe um subcomando"
fi

if [[ "$RAW_CMD" =~ [\;\|\&\$\`\>\<\\\(\)\{\}\'\"\*\?\~\[\]] ]] || [[ "$RAW_CMD" == *$'\n'* ]] || [[ "$RAW_CMD" == *$'\r'* ]]; then
    deny "metacaractere de shell proibido"
fi

read -ra ARGS <<< "$RAW_CMD"
if [ "${#ARGS[@]}" -eq 0 ]; then
    deny "comando vazio"
fi

for tok in "${ARGS[@]}"; do
    if [[ ! "$tok" =~ ^[a-zA-Z0-9._:/#-]+$ ]]; then
        deny "token invalido: $tok"
    fi
done

SUBCMD="${ARGS[0]}"
APPROVED=0
LABELED=0
POSITIONAL=()
for arg in "${ARGS[@]:1}"; do
    if [ "$arg" = "--approved" ]; then
        APPROVED=1
    elif [ "$arg" = "--labeled" ]; then
        LABELED=1
    elif [[ "$arg" == -* ]]; then
        deny "flag nao permitida: $arg"
    else
        POSITIONAL+=("$arg")
    fi
done

if [ "$LABELED" -eq 1 ] && [ "$SUBCMD" != "agy-run" ]; then
    deny "flag --labeled permitida apenas em agy-run"
fi

require_approved() {
    if [ "$APPROVED" -ne 1 ] || [ "$LABELED" -ne 0 ]; then
        deny "acao de nivel 2 exige --approved explicito"
    fi
}

require_agy_mode() {
    if [ "$APPROVED" -eq 1 ] && [ "$LABELED" -eq 1 ]; then
        deny "modos --approved e --labeled sao mutuamente exclusivos"
    fi
    if [ "$APPROVED" -ne 1 ] && [ "$LABELED" -ne 1 ]; then
        deny "agy-run exige --approved ou --labeled"
    fi
}

parse_lines() {
    local val="${1:-100}"
    if [[ ! "$val" =~ ^[0-9]+$ ]] || [ "$val" -lt 1 ] || [ "$val" -gt 500 ]; then
        deny "numero de linhas invalido (1..500): $val"
    fi
    printf '%s' "$val"
}

run_drift() {
    if [ -n "${BLAU_OPS_CONF:-}" ]; then
        "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/blau-ops-drift.sh" "$CONF_FILE"
    else
        sudo -n -u "$STACKS_USER" /usr/local/sbin/blau-ops-drift
    fi
}

case "$SUBCMD" in
    status)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "status nao aceita argumentos"
        audit_log "ALLOW-L0" "$RAW_CMD"
        if [ "$DRY_RUN" = "1" ]; then
            echo "[DRY-RUN] status"
        else
            uptime
            df -h /
            free -m
        fi
        ;;
    units)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "units nao aceita argumentos"
        audit_log "ALLOW-L0" "$RAW_CMD"
        IFS=',' read -ra UNITS <<< "${ALLOWED_UNITS:-}"
        for u in "${UNITS[@]}"; do
            [ -n "$u" ] || continue
            run_priv /bin/systemctl status "$u" --no-pager || true
        done
        ;;
    unit)
        [ "${#POSITIONAL[@]}" -eq 1 ] || deny "uso: unit <nome>"
        UNIT="${POSITIONAL[0]}"
        in_csv "$UNIT" "${ALLOWED_UNITS:-}" || deny "unidade fora da allowlist: $UNIT"
        audit_log "ALLOW-L0" "$RAW_CMD"
        run_priv /bin/systemctl status "$UNIT" --no-pager
        ;;
    logs)
        [ "${#POSITIONAL[@]}" -ge 1 ] && [ "${#POSITIONAL[@]}" -le 2 ] || deny "uso: logs <unidade> [linhas]"
        UNIT="${POSITIONAL[0]}"
        LINES="$(parse_lines "${POSITIONAL[1]:-100}")"
        in_csv "$UNIT" "${ALLOWED_UNITS:-}" || deny "unidade fora da allowlist: $UNIT"
        audit_log "ALLOW-L0" "$RAW_CMD"
        if [ "$DRY_RUN" = "1" ]; then
            echo "[DRY-RUN] journalctl -u $UNIT -n $LINES"
        else
            sudo -n /usr/bin/journalctl -u "$UNIT" -n 500 --no-pager | tail -n "$LINES"
        fi
        ;;
    containers)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "containers nao aceita argumentos"
        audit_log "ALLOW-L0" "$RAW_CMD"
        run_priv /usr/bin/docker ps -a
        ;;
    clogs)
        [ "${#POSITIONAL[@]}" -ge 1 ] && [ "${#POSITIONAL[@]}" -le 2 ] || deny "uso: clogs <container> [linhas]"
        CTR="${POSITIONAL[0]}"
        LINES="$(parse_lines "${POSITIONAL[1]:-100}")"
        in_csv "$CTR" "${ALLOWED_CONTAINERS:-}" || deny "container fora da allowlist: $CTR"
        audit_log "ALLOW-L0" "$RAW_CMD"
        if [ "$DRY_RUN" = "1" ]; then
            echo "[DRY-RUN] docker logs --tail $LINES $CTR"
        else
            sudo -n /usr/bin/docker logs --tail 500 "$CTR" 2>&1 | tail -n "$LINES"
        fi
        ;;
    ports)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "ports nao aceita argumentos"
        audit_log "ALLOW-L0" "$RAW_CMD"
        run_priv /usr/bin/ss -tulpn
        ;;
    stacks)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "stacks nao aceita argumentos"
        audit_log "ALLOW-L0" "$RAW_CMD"
        echo "${ALLOWED_STACKS:-}" | tr ',' '\n'
        ;;
    stack)
        [ "${#POSITIONAL[@]}" -eq 1 ] || deny "uso: stack <nome>"
        STACK="${POSITIONAL[0]}"
        in_csv "$STACK" "${ALLOWED_STACKS:-}" || deny "stack fora da allowlist: $STACK"
        audit_log "ALLOW-L0" "$RAW_CMD"
        run_priv /usr/bin/docker compose -f "$STACKS_DIR/$STACK/compose.yaml" ps
        ;;
    drift)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "drift nao aceita argumentos"
        audit_log "ALLOW-L0" "$RAW_CMD"
        if [ "$DRY_RUN" = "1" ]; then
            echo "[DRY-RUN] drift"
        else
            run_drift
        fi
        ;;
    restart|reload)
        [ "${#POSITIONAL[@]}" -eq 1 ] || deny "uso: $SUBCMD <alvo>"
        TARGET="${POSITIONAL[0]}"
        if in_csv "$TARGET" "${ALLOWED_UNITS:-}"; then
            if in_csv "$TARGET" "${CRITICAL_UNITS:-}"; then
                require_approved
                audit_log "ALLOW-L2" "$RAW_CMD"
            else
                audit_log "ALLOW-L1" "$RAW_CMD"
            fi
            run_priv /bin/systemctl "$SUBCMD" "$TARGET"
        elif in_csv "$TARGET" "${ALLOWED_CONTAINERS:-}"; then
            [ "$SUBCMD" = "restart" ] || deny "reload nao suportado para container: $TARGET"
            audit_log "ALLOW-L1" "$RAW_CMD"
            run_priv /usr/bin/docker restart "$TARGET"
        else
            deny "alvo fora da allowlist: $TARGET"
        fi
        ;;
    sync)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "sync nao aceita argumentos"
        if [ "$DRY_RUN" = "1" ]; then
            audit_log "ALLOW-L1" "$RAW_CMD"
            echo "[DRY-RUN] sync"
            exit 0
        fi
        audit_log "ALLOW-L1" "$RAW_CMD"
        if [ -n "${BLAU_OPS_CONF:-}" ]; then
            "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/blau-ops-sync.sh" "$CONF_FILE"
        else
            sudo -n -u "$STACKS_USER" /usr/local/sbin/blau-ops-sync
        fi
        ;;
    stack-update)
        [ "${#POSITIONAL[@]}" -eq 1 ] || deny "uso: stack-update <nome>"
        STACK="${POSITIONAL[0]}"
        in_csv "$STACK" "${ALLOWED_STACKS:-}" || deny "stack fora da allowlist: $STACK"
        if in_csv "$STACK" "${CRITICAL_STACKS:-}"; then
            require_approved
            audit_log "ALLOW-L2" "$RAW_CMD"
        else
            audit_log "ALLOW-L1" "$RAW_CMD"
        fi
        CF="$STACKS_DIR/$STACK/compose.yaml"
        run_priv /usr/bin/docker compose -f "$CF" images -q
        run_priv /usr/bin/docker compose -f "$CF" pull
        run_priv /usr/bin/docker compose -f "$CF" up -d --remove-orphans
        run_priv /usr/bin/docker compose -f "$CF" images -q
        run_priv /usr/bin/docker compose -f "$CF" ps
        ;;
    apt-update)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "apt-update nao aceita argumentos"
        require_approved
        audit_log "ALLOW-L2" "$RAW_CMD"
        run_priv /usr/bin/apt-get update
        ;;
    apt-install)
        [ "${#POSITIONAL[@]}" -eq 1 ] || deny "uso: apt-install <pacote> --approved"
        PKG="${POSITIONAL[0]}"
        if [[ ! "$PKG" =~ ^[a-z0-9][a-z0-9.+_-]{0,63}$ ]]; then
            deny "nome de pacote invalido: $PKG"
        fi
        require_approved
        audit_log "ALLOW-L2" "$RAW_CMD"
        run_priv /usr/local/sbin/blau-ops-apt-install "$PKG"
        ;;
    prune)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "prune nao aceita argumentos"
        require_approved
        audit_log "ALLOW-L2" "$RAW_CMD"
        run_priv /usr/bin/docker image prune -f
        ;;
    reboot)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "reboot nao aceita argumentos"
        require_approved
        audit_log "ALLOW-L2" "$RAW_CMD"
        run_priv /bin/systemctl reboot
        ;;
    sandbox)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "sandbox nao aceita argumentos"
        in_csv "blau-sandbox" "${ALLOWED_CONTAINERS:-}" || deny "sandbox nao habilitada neste host"
        audit_log "ALLOW-L1" "$RAW_CMD"
        if [ "$DRY_RUN" = "1" ]; then
            echo "[DRY-RUN] docker exec -it blau-sandbox tmux new-session -A -s blau"
        elif [ -t 0 ]; then
            exec sudo -n /usr/bin/docker exec -it blau-sandbox tmux new-session -A -s blau
        else
            exec sudo -n /usr/bin/docker exec -i blau-sandbox /bin/bash
        fi
        ;;
    sandbox-status)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "sandbox-status nao aceita argumentos"
        in_csv "blau-sandbox" "${ALLOWED_CONTAINERS:-}" || deny "sandbox nao habilitada neste host"
        audit_log "ALLOW-L0" "$RAW_CMD"
        run_priv /usr/bin/docker inspect --format '{{.State.Status}} health={{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}} started={{.State.StartedAt}} cpus={{.HostConfig.NanoCpus}} mem={{.HostConfig.Memory}} pids={{.HostConfig.PidsLimit}}' blau-sandbox
        ;;
    agy-status)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "agy-status nao aceita argumentos"
        [ "${NODE_NAME:-}" = "obizero" ] || deny "excecao AGY habilitada apenas no obizero"
        audit_log "ALLOW-L0" "$RAW_CMD"
        run_priv /usr/local/sbin/blau-agy-ctl status
        ;;
    agy-run)
        [ "${#POSITIONAL[@]}" -eq 1 ] || deny "uso: agy-run [<repo>#]<ticket> <--approved|--labeled>"
        [ "${NODE_NAME:-}" = "obizero" ] || deny "excecao AGY habilitada apenas no obizero"
        require_agy_mode
        TARGET="${POSITIONAL[0]}"
        if [[ "$TARGET" == *#* ]]; then
            REPO="${TARGET%%#*}"
            TICKET="${TARGET#*#}"
            if [[ ! "$REPO" =~ ^[a-zA-Z0-9._-]+$ ]]; then
                deny "nome de repositorio invalido: $REPO"
            fi
        else
            REPO="tulipa-infra"
            TICKET="$TARGET"
        fi
        if [[ ! "$TICKET" =~ ^[0-9]+$ ]] || [ "$TICKET" -le 0 ]; then
            deny "numero de ticket invalido: $TICKET"
        fi
        MODE="approved"
        [ "$LABELED" -eq 1 ] && MODE="labeled"
        audit_log "ALLOW-L2" "$RAW_CMD"
        run_priv /usr/local/bin/blau-agy-launch "${REPO}#${TICKET}" "--${MODE}"
        ;;
    agy-cancel)
        [ "${#POSITIONAL[@]}" -eq 1 ] || deny "uso: agy-cancel <id>"
        [ "${NODE_NAME:-}" = "obizero" ] || deny "excecao AGY habilitada apenas no obizero"
        DISPATCH_ID="${POSITIONAL[0]}"
        if [[ ! "$DISPATCH_ID" =~ ^[A-Za-z0-9_-]+$ ]]; then
            deny "id de despacho invalido: $DISPATCH_ID"
        fi
        audit_log "ALLOW-L1" "$RAW_CMD"
        run_priv /usr/local/sbin/blau-agy-ctl cancel "$DISPATCH_ID"
        ;;
    agy-log)
        [ "${#POSITIONAL[@]}" -eq 1 ] || deny "uso: agy-log <id>"
        [ "${NODE_NAME:-}" = "obizero" ] || deny "excecao AGY habilitada apenas no obizero"
        DISPATCH_ID="${POSITIONAL[0]}"
        if [[ ! "$DISPATCH_ID" =~ ^[A-Za-z0-9_-]+$ ]]; then
            deny "id de despacho invalido: $DISPATCH_ID"
        fi
        audit_log "ALLOW-L0" "$RAW_CMD"
        run_priv /usr/local/sbin/blau-agy-ctl log "$DISPATCH_ID"
        ;;
    agy-stop)
        [ "${#POSITIONAL[@]}" -eq 0 ] || deny "agy-stop nao aceita argumentos"
        [ "${NODE_NAME:-}" = "obizero" ] || deny "excecao AGY habilitada apenas no obizero"
        audit_log "ALLOW-L1" "$RAW_CMD"
        run_priv /usr/local/sbin/blau-agy-ctl stop
        ;;
    *)
        deny "subcomando desconhecido: $SUBCMD"
        ;;
esac
