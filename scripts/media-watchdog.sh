#!/usr/bin/env bash
# ==============================================================================
# media-watchdog.sh - Monitor Contínuo e Autocura de Serviços e Sccache
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Ticket #62
# ==============================================================================
set -euo pipefail

LOG_TAG="media-watchdog"
HD1_MOUNT="${HD1_MOUNT:-/media/hd1}"
HD2_MOUNT="${HD2_MOUNT:-/media/hd2}"
SCCACHE_BIN="${SCCACHE_BIN:-/usr/local/bin/sccache}"
SCCACHE_DIR="${SCCACHE_DIR:-/var/cache/sccache}"
WATCHDOG_PAUSED_DIR="${WATCHDOG_PAUSED_DIR:-/var/lib/media-watchdog/paused}"

# Paths das stacks Docker Compose
REPO_ROOT="/home/lumen/src/tulipa-infra"
[ -d "$REPO_ROOT" ] || REPO_ROOT="/home/lumen/src/baquara-infra"
if [ -d "$REPO_ROOT" ]; then
    MEDIA_COMPOSE="$REPO_ROOT/obizero/stacks/media/compose.yaml"
    FORGEJO_COMPOSE="$REPO_ROOT/obizero/stacks/forgejo/compose.yaml"
    RUNNER_COMPOSE="$REPO_ROOT/obizero/stacks/forgejo-runner/compose.yaml"
    INFRA_COMPOSE="$REPO_ROOT/obizero/stacks/infra/compose.yaml"
else
    MEDIA_COMPOSE="/home/lumen/stacks/media/compose.yaml"
    FORGEJO_COMPOSE="/home/lumen/stacks/forgejo/compose.yml"
    RUNNER_COMPOSE="/home/lumen/stacks/forgejo-runner/compose.yml"
    INFRA_COMPOSE="/home/lumen/stacks/infra/compose.yml"
fi

# ------------------------------------------------------------------------------
# 1. AUTOCURA DE DEADLOCK E PROCESSOS DEFUNTOS DO SCCACHE
# ------------------------------------------------------------------------------
check_and_heal_sccache() {
    if [ ! -x "$SCCACHE_BIN" ]; then
        return 0
    fi

    # Se diretório de cache estiver inacessível, não forçar I/O
    if [ ! -d "$SCCACHE_DIR" ]; then
        return 0
    fi

    # Não interferir se houver compilação de CI ou cargo em andamento
    if docker ps --format "{{.Names}}" 2>/dev/null | grep -q "FORGEJO-ACTIONS-TASK" || pgrep -f "cargo" >/dev/null 2>&1; then
        return 0
    fi

    local deadlock_detected=0

    # Probe: Responsividade a comandos de estatísticas com timeout estrito de 15s
    # Apenas declara deadlock se o daemon realmente não responder quando ocioso
    if ! timeout 15 env SCCACHE_DIR="$SCCACHE_DIR" "$SCCACHE_BIN" --show-stats >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "ALERTA: sccache não respondeu ao probe em 15 segundos (deadlock provável)."
        deadlock_detected=1
    fi

    # Ação Corretiva
    if [ "$deadlock_detected" -eq 1 ]; then
        logger -t "$LOG_TAG" "Iniciando mitigação do sccache: encerrando processos travados..."
        timeout 3 env SCCACHE_DIR="$SCCACHE_DIR" "$SCCACHE_BIN" --stop-server >/dev/null 2>&1 || true
        pkill -9 -f "$SCCACHE_BIN" >/dev/null 2>&1 || true

        logger -t "$LOG_TAG" "Expurgando travas residuais (*.lock) e temporários em $SCCACHE_DIR..."
        find "$SCCACHE_DIR" -maxdepth 2 -name "*.lock" -delete 2>/dev/null || true
        find "$SCCACHE_DIR" -maxdepth 2 -name "*.tmp*" -delete 2>/dev/null || true

        # Reabrir permissões defensivas para evitar erros em compilações concorrentes
        chmod 777 "$SCCACHE_DIR" 2>/dev/null || true

        logger -t "$LOG_TAG" "Cura de deadlock do sccache concluída com sucesso."
    fi
}

# ------------------------------------------------------------------------------
# 2. AUTO-REINÍCIO DE CONTÊINERES CAÍDOS OU FALHOS
# ------------------------------------------------------------------------------
# Retorna 0 se o contêiner foi parado/pausado intencionalmente (marcador, label ou evento stop).
is_container_manually_paused() {
    local name="$1"

    if [ -f "$WATCHDOG_PAUSED_DIR/$name" ]; then
        return 0
    fi

    local ignore_label
    ignore_label=$(docker inspect --format '{{index .Config.Labels "watchdog.ignore"}}' "$name" 2>/dev/null || true)
    if [ "$ignore_label" = "true" ]; then
        return 0
    fi

    local finished_at since_ts until_ts stop_ev
    finished_at=$(docker inspect --format '{{.State.FinishedAt}}' "$name" 2>/dev/null || true)
    if [ -n "$finished_at" ] && [ "$finished_at" != "0001-01-01T00:00:00Z" ]; then
        local fin_epoch
        if fin_epoch=$(date -d "$finished_at" +%s 2>/dev/null); then
            since_ts=$((fin_epoch - 5))
            until_ts=$((fin_epoch + 2))
            stop_ev=$(docker events --since "$since_ts" --until "$until_ts" --filter "container=$name" --filter "event=stop" --format '{{.Action}}' 2>/dev/null || true)
            if echo "$stop_ev" | grep -q "stop"; then
                return 0
            fi
        fi
    fi

    return 1
}

check_and_restart_containers() {
    if command -v systemctl >/dev/null 2>&1 && ! systemctl is-active --quiet docker; then
        return 0
    fi

    local dead_or_exited
    dead_or_exited=$(docker ps -a --filter "status=dead" --filter "status=exited" --format "{{.Names}} {{.Status}}" 2>/dev/null || true)

    if [ -z "$dead_or_exited" ]; then
        return 0
    fi

    while read -r name status; do
        [ -z "$name" ] && continue
        case "$name" in
            FORGEJO-ACTIONS-TASK-*|*runner*run*|*init*)
                continue
                ;;
        esac

        case "$status" in
            *"Exited (0)"*)
                continue
                ;;
            *)
                if is_container_manually_paused "$name"; then
                    logger -t "$LOG_TAG" "Contêiner $name parado/pausado manualmente; mantendo estado parado."
                    continue
                fi
                logger -t "$LOG_TAG" "Contêiner anormal detectado: $name ($status). Tentando reinício suave..."
                docker restart "$name" >/dev/null 2>&1 || true
                ;;
        esac
    done <<< "$dead_or_exited"
}

# ------------------------------------------------------------------------------
# 3. VERIFICAÇÃO DE SAÚDE DAS STACKS ESSENCIAIS
# ------------------------------------------------------------------------------
check_compose_stacks() {
    if command -v systemctl >/dev/null 2>&1 && ! systemctl is-active --quiet docker; then
        return 0
    fi

    local stacks=("$MEDIA_COMPOSE" "$FORGEJO_COMPOSE" "$RUNNER_COMPOSE" "$INFRA_COMPOSE")
    for compose_file in "${stacks[@]}"; do
        if [ -f "$compose_file" ]; then
            local stack_dir
            stack_dir=$(dirname "$compose_file")
            if ! docker compose -f "$compose_file" ps --status running --format "{{.Name}}" 2>/dev/null | grep -q .; then
                logger -t "$LOG_TAG" "AVISO: Stack em $stack_dir sem contêineres ativos. Acionando compose up..."
                docker compose -f "$compose_file" up -d 2>/dev/null || true
            fi
        fi
    done
}

main() {
    check_and_heal_sccache
    check_and_restart_containers
    check_compose_stacks
}

main "$@"
