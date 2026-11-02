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
SCCACHE_DIR="${SCCACHE_DIR:-$HD1_MOUNT/forgejo-cache/sccache}"

# Paths das stacks Docker Compose
REPO_ROOT="/home/lumen/src/baquara-infra"
if [ -d "$REPO_ROOT" ]; then
    MEDIA_COMPOSE="$REPO_ROOT/obizero/stacks/media/compose.yml"
    FORGEJO_COMPOSE="$REPO_ROOT/obizero/stacks/forgejo/compose.yml"
    RUNNER_COMPOSE="$REPO_ROOT/obizero/stacks/forgejo-runner/compose.yml"
    INFRA_COMPOSE="$REPO_ROOT/obizero/stacks/infra/compose.yml"
else
    MEDIA_COMPOSE="/home/lumen/stacks/media/docker-compose.yml"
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

    # Se HD1 não estiver montado ou diretório inacessível, não forçar I/O
    if ! mountpoint -q "$HD1_MOUNT" 2>/dev/null || [ ! -d "$SCCACHE_DIR" ]; then
        return 0
    fi

    local deadlock_detected=0

    # Probe 1: Responsividade a comandos de estatísticas com timeout estrito de 5s
    if ! timeout 5 env SCCACHE_DIR="$SCCACHE_DIR" "$SCCACHE_BIN" --show-stats >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "ALERTA: sccache não respondeu ao probe em 5 segundos (deadlock provável)."
        deadlock_detected=1
    fi

    # Probe 2: Identificação de processos zumbis ou defunct do sccache
    if pgrep -f "\[sccache\] <defunct>" >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "ALERTA: Processo zumbi '[sccache] <defunct>' identificado no sistema."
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
check_and_restart_containers() {
    # Validar se o daemon do Docker está rodando
    if command -v systemctl >/dev/null 2>&1 && ! systemctl is-active --quiet docker; then
        return 0
    fi

    # Só atuar se o HD1 estiver montado e respondendo normalmente
    if ! mountpoint -q "$HD1_MOUNT" 2>/dev/null || ! timeout 2 ls "$HD1_MOUNT" >/dev/null 2>&1; then
        return 0
    fi

    local active_stacks=()
    [ -f "$FORGEJO_COMPOSE" ] && active_stacks+=("$FORGEJO_COMPOSE")
    [ -f "$INFRA_COMPOSE" ] && active_stacks+=("$INFRA_COMPOSE")
    [ -f "$RUNNER_COMPOSE" ] && active_stacks+=("$RUNNER_COMPOSE")

    # Stack de mídia requer HD2 montado além de HD1
    if mountpoint -q "$HD2_MOUNT" 2>/dev/null && timeout 2 ls "$HD2_MOUNT" >/dev/null 2>&1; then
        [ -f "$MEDIA_COMPOSE" ] && active_stacks+=("$MEDIA_COMPOSE")
    fi

    for compose_file in "${active_stacks[@]}"; do
        # Listar contêineres em estado anormal (exited não zero ou dead)
        local failed_entries
        failed_entries=$(docker compose -f "$compose_file" ps -a --format "{{.Name}}||{{.State}}||{{.Status}}" 2>/dev/null || true)

        if [ -z "$failed_entries" ]; then
            continue
        fi

        while IFS= read -r entry; do
            [ -z "$entry" ] && continue
            local c_name c_state c_status
            c_name=$(echo "$entry" | awk -F'[|][|]' '{print $1}')
            c_state=$(echo "$entry" | awk -F'[|][|]' '{print $2}')
            c_status=$(echo "$entry" | awk -F'[|][|]' '{print $3}')

            # Ignorar tarefas efêmeras legítimas ou contêineres deliberadamente encerrados com 0
            if echo "$c_status" | grep -q "Exited (0)"; then
                continue
            fi

            if [ "$c_state" = "exited" ] || [ "$c_state" = "dead" ]; then
                logger -t "$LOG_TAG" "ALERTA: Contêiner falho detectado: $c_name (Estado: $c_state, Status: $c_status)."
                logger -t "$LOG_TAG" "Reiniciando serviço para $c_name via docker compose (--pull never)..."
                docker compose -f "$compose_file" up -d --pull never || true
            fi
        done <<< "$failed_entries"
    done
}

# ------------------------------------------------------------------------------
# Execução Principal
# ------------------------------------------------------------------------------
main() {
    check_and_heal_sccache
    check_and_restart_containers
}

main "$@"
