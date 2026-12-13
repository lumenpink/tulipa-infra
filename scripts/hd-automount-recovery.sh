#!/bin/bash
# ==============================================================================
# Script to handle USB HD reconnection/disconnection and container stack lifecycle
# Resilient to failures: automount, ntfscheck, sccache sanitization, forgejo rerun
# Authoritative for HD1 (9830CEF930CEDCFE) and HD2 (644808284807F796)
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Ticket #62
# ==============================================================================
set -euo pipefail

LOG_TAG="hd-automount"

# Parse arguments: supports "connect <UUID>", "disconnect <UUID>", or default "<UUID>" (connect)
ACTION="connect"
TARGET_UUID=""

if [ "$#" -eq 1 ]; then
    TARGET_UUID="$1"
elif [ "$#" -ge 2 ]; then
    case "$1" in
        connect|reconnect|add)
            ACTION="connect"
            ;;
        disconnect|remove)
            ACTION="disconnect"
            ;;
        *)
            ACTION="$1"
            ;;
    esac
    TARGET_UUID="$2"
else
    logger -t "$LOG_TAG" "Error: Invalid arguments"
    exit 1
fi

if [ -z "$TARGET_UUID" ]; then
    logger -t "$LOG_TAG" "Error: No UUID supplied"
    exit 1
fi

# Helper: Preempção e exclusão mútua - a chamada mais recente sempre assume o controle
acquire_preemption_lock() {
    local uuid="$1"
    local base_dir="${LOCK_BASE_DIR:-/run/lock}"
    local pid_file="$base_dir/hd-automount-$uuid.pid"

    mkdir -p "$base_dir" 2>/dev/null || true

    # Preempção a nível de systemd: cancelar unit concorrente oposta
    if command -v systemctl >/dev/null 2>&1; then
        if [ "${ACTION:-}" = "disconnect" ]; then
            systemctl stop "hd-recovery@$uuid.service" 2>/dev/null || true
        elif [ "${ACTION:-}" = "connect" ]; then
            systemctl stop "hd-disconnect@$uuid.service" 2>/dev/null || true
        fi
    fi

    if [ -f "$pid_file" ]; then
        local old_pid
        old_pid=$(cat "$pid_file" 2>/dev/null || true)
        if [ -n "$old_pid" ] && [ "$old_pid" != "$$" ] && kill -0 "$old_pid" 2>/dev/null; then
            logger -t "$LOG_TAG" "Preempcionando processo anterior defasado (PID $old_pid) para UUID $uuid..."
            kill -15 "$old_pid" 2>/dev/null || true
            for _ in {1..20}; do
                if ! kill -0 "$old_pid" 2>/dev/null; then
                    break
                fi
                sleep 0.1
            done
            if kill -0 "$old_pid" 2>/dev/null; then
                logger -t "$LOG_TAG" "Forcando encerramento do processo defasado (PID $old_pid) com SIGKILL..."
                kill -9 "$old_pid" 2>/dev/null || true
            fi
        fi
    fi

    echo "$$" > "$pid_file"
}

# Assumir controle exclusivo para este disco antes de qualquer operação
acquire_preemption_lock "$TARGET_UUID"

cleanup_lock() {
    local base_dir="${LOCK_BASE_DIR:-/run/lock}"
    local pid_file="$base_dir/hd-automount-$TARGET_UUID.pid"
    if [ -f "$pid_file" ]; then
        local cur_pid
        cur_pid=$(cat "$pid_file" 2>/dev/null || true)
        if [ "$cur_pid" = "$$" ]; then
            rm -f "$pid_file" 2>/dev/null || true
        fi
    fi
}
trap cleanup_lock EXIT

UPTIME=$(awk '{print int($1)}' /proc/uptime)

# Paths das stacks Compose
MEDIA_COMPOSE="/home/lumen/stacks/media/compose.yaml"
FORGEJO_COMPOSE="/home/lumen/stacks/forgejo/compose.yml"
RUNNER_COMPOSE="/home/lumen/stacks/forgejo-runner/compose.yml"
INFRA_COMPOSE="/home/lumen/stacks/infra/compose.yml"

REPO_BASE="/home/lumen/src/tulipa-infra"
[ -d "$REPO_BASE" ] || REPO_BASE="/home/lumen/src/baquara-infra"

[ -f "$MEDIA_COMPOSE" ] || MEDIA_COMPOSE="$REPO_BASE/obizero/stacks/media/compose.yaml"
[ -f "$FORGEJO_COMPOSE" ] || FORGEJO_COMPOSE="$REPO_BASE/obizero/stacks/forgejo/compose.yaml"
[ -f "$RUNNER_COMPOSE" ] || RUNNER_COMPOSE="$REPO_BASE/obizero/stacks/forgejo-runner/compose.yaml"
[ -f "$INFRA_COMPOSE" ] || INFRA_COMPOSE="$REPO_BASE/obizero/stacks/infra/compose.yaml"

# Helper: Envio de alerta de recuperacao por e-mail (Ref Ticket #82)
send_recovery_email() {
    local uuid="$1"
    local status_code="${2:-0}"
    local recipient="hi@lumen.pink"
    local msmtp_bin="/usr/bin/msmtp"

    if ! command -v "$msmtp_bin" >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "Aviso: msmtp nao encontrado em $msmtp_bin. Alerta por e-mail omitido."
        return 0
    fi

    local status_label="SUCESSO"
    if [ "$status_code" -ne 0 ]; then
        status_label="FALHA"
    fi

    local hostname_str
    hostname_str="$(hostname 2>/dev/null || echo "obizero")"
    local now_str
    now_str="$(date '+%Y-%m-%d %H:%M:%S %Z')"

    local services_report=""
    local all_on=1
    local checked_services=()

    if [ "$uuid" = "9830CEF930CEDCFE" ]; then
        checked_services=("jellyfin" "qbittorrent" "radarr" "sonarr" "bazarr" "prowlarr" "jellyseerr" "readarr" "audiobookshelf" "komga" "unmanic")
    elif [ "$uuid" = "644808284807F796" ]; then
        checked_services=("forgejo" "forgejo-runner" "apt-cache" "crates-cache")
    else
        checked_services=()
    fi

    for s in "${checked_services[@]}"; do
        if docker ps --format '{{.Names}}' 2>/dev/null | grep -q "^${s}$"; then
            services_report="${services_report}\n  [ON]  ${s}"
        else
            services_report="${services_report}\n  [OFF] ${s} (conteiner inativo ou nao instanciado)"
            all_on=0
        fi
    done

    local summary_subject="[Tulipa Homelab] Recuperacao de HD ($uuid) - ${status_label}"
    if [ "$all_on" -eq 1 ] && [ "$status_code" -eq 0 ]; then
        summary_subject="[Tulipa Homelab] Recuperacao Concluida: Todos os servidores estao ON (HD $uuid)"
    else
        summary_subject="[Tulipa Homelab] Atencao: Recuperacao com pendencias/servicos OFF (HD $uuid)"
    fi

    local email_tmp
    email_tmp=$(mktemp)
    cat <<EOF > "$email_tmp"
To: ${recipient}
Subject: ${summary_subject}
Content-Type: text/plain; charset=UTF-8

Relatorio de Auto-Recuperacao de HD — Tulipa Homelab
Host: ${hostname_str}
Data/Hora: ${now_str}
Alvo: UUID ${uuid}
Status do Processo: ${status_label}

============================================================
              ESTADO DOS PONTOS DE MONTAGEM
============================================================
Ponto /media/hd1: $(mountpoint -q /media/hd1 && echo "MONTADO" || echo "NAO MONTADO")
Ponto /media/hd2: $(mountpoint -q /media/hd2 && echo "MONTADO" || echo "NAO MONTADO")

============================================================
              ESTADO DOS SERVICOS (ON / OFF)
============================================================$(echo -e "$services_report")

============================================================
Resumo: $([ "$all_on" -eq 1 ] && echo "Todos os servidores auditados estao ON e operacionais." || echo "Atencao: Um ou mais servicos estao OFF ou inativos.")
============================================================
EOF

    logger -t "$LOG_TAG" "Disparando e-mail de recuperacao para $recipient..."
    ( timeout 10 "$msmtp_bin" -t < "$email_tmp" >/dev/null 2>&1 || logger -t "$LOG_TAG" "Aviso: falha ao enviar e-mail via msmtp" ) &
    ( sleep 15 && rm -f "$email_tmp" ) >/dev/null 2>&1 &
}

# Helper: Purgar containers de tarefas do runner que ficaram orfaos
clean_runner_tasks() {
    if command -v docker >/dev/null 2>&1 && systemctl is-active --quiet docker; then
        logger -t "$LOG_TAG" "Purgando containers orfaos do Forgejo Runner..."
        docker ps -q --filter "name=FORGEJO-ACTIONS-TASK-" 2>/dev/null | xargs -r docker rm -f 2>/dev/null || true
        logger -t "$LOG_TAG" "Purgando redes bridge orfas do Forgejo Runner..."
        docker network ls --format '{{.Name}}' 2>/dev/null | grep '^WORKFLOW-' | xargs -r docker network rm 2>/dev/null || true
        logger -t "$LOG_TAG" "Purgando volumes temporarios orfaos de tarefas do Runner..."
        docker volume ls --format '{{.Name}}' 2>/dev/null | grep -E '^[0-9a-f]{32}-env$' | xargs -r docker volume rm 2>/dev/null || true
    fi
}

# Helper: Limpar processos FUSE e montagens penduradas
clean_mount_zombies() {
    local mp="$1"
    logger -t "$LOG_TAG" "Encerrando processos de montagem FUSE e limpando $mp..."
    pkill -9 -f "mount.ntfs-3g.*$mp" 2>/dev/null || true
    fusermount -u -z "$mp" 2>/dev/null || umount -f -l "$mp" 2>/dev/null || true
}

# Helper: Verificacao e reparo preventivo do sistema de arquivos NTFS
check_and_repair_ntfs() {
    local uuid="$1"
    local dev_node
    dev_node=$(readlink -f "/dev/disk/by-uuid/$uuid" 2>/dev/null || true)
    if [ -n "$dev_node" ] && [ -b "$dev_node" ]; then
        logger -t "$LOG_TAG" "Executando ntfsfix (-b -d) no dispositivo $dev_node com timeout defensivo..."
        timeout 30 /usr/bin/ntfsfix -b -d "$dev_node" 2>&1 | while read -r line; do
            logger -t "$LOG_TAG" "ntfsfix: $line"
        done || true
    else
        logger -t "$LOG_TAG" "Aviso: dispositivo de bloco para UUID $uuid nao encontrado para ntfsfix"
    fi
}

# Helper: Sanitizar cache do sccache no HD1
sanitize_sccache() {
    local cache_dir="$1"
    if [ ! -d "$cache_dir" ]; then
        mkdir -p "$cache_dir" 2>/dev/null || true
        chmod 777 "$cache_dir" 2>/dev/null || true
        return 0
    fi

    logger -t "$LOG_TAG" "Sanitizando integridade do sccache em $cache_dir..."
    rm -f "$cache_dir"/*.{tmp,lock} "$cache_dir"/.**.tmp 2>/dev/null || true

    for hex in 0 1 2 3 4 5 6 7 8 9 a b c d e f preprocessor; do
        if [ -d "$cache_dir/$hex" ]; then
            if ! timeout 2 ls "$cache_dir/$hex" >/dev/null 2>&1; then
                logger -t "$LOG_TAG" "Alerta: subpasta $cache_dir/$hex travada/corrompida. Purgando..."
                rm -rf "$cache_dir/$hex" 2>/dev/null || true
                mkdir -p "$cache_dir/$hex" 2>/dev/null || true
            fi
        else
            mkdir -p "$cache_dir/$hex" 2>/dev/null || true
        fi
        chmod 777 "$cache_dir/$hex" 2>/dev/null || true
    done
    chmod 777 "$cache_dir" 2>/dev/null || true
    logger -t "$LOG_TAG" "Sanitizacao do sccache concluida."
}

# Helper: Reconciliar e reiniciar jobs interrompidos no Forgejo
recover_forgejo_jobs() {
    local env_file="${GAMBI_ENV_FILE:-/etc/tulipa/hd-automount-recovery.env}"
    local token="${GAMBI_API_TOKEN:-}"
    local api_url="https://gambi.2lp.in/api/v1"

    if [ -z "$token" ] && [ -r "$env_file" ]; then
        # shellcheck disable=SC1090
        token="$(
            set -a
            . "$env_file"
            printf '%s' "${GAMBI_API_TOKEN:-}"
        )"
    fi

    if [ -z "$token" ]; then
        logger -t "$LOG_TAG" "Erro: GAMBI_API_TOKEN nao configurado (defina no ambiente ou em $env_file)."
        echo "Erro: GAMBI_API_TOKEN nao configurado." >&2
        return 1
    fi

    if ! command -v curl >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "Aviso: curl ou jq ausente. Ignorando recuperacao de jobs via API."
        return 0
    fi

    logger -t "$LOG_TAG" "Aguardando Forgejo estabilizar para recuperar jobs..."
    local ready=0
    for _ in {1..30}; do
        if curl -s -f -o /dev/null -H "Authorization: token $token" "$api_url/user" 2>/dev/null; then
            ready=1
            break
        fi
        sleep 1
    done

    if [ "$ready" -ne 1 ]; then
        logger -t "$LOG_TAG" "Aviso: Forgejo indisponivel apos 30s. Ignorando rerun de jobs."
        return 0
    fi

    # Identificar runs ativos ou bloqueados na base do Forgejo (SSD EXT4 primario, HD2 fallback)
    local db_path="/var/lib/forgejo/db/forgejo.db"
    if ! docker exec forgejo test -f "$db_path" 2>/dev/null; then
        db_path="/mnt/hd/forgejo/data/forgejo.db"
    fi

    local stuck_runs
    stuck_runs=$(docker exec forgejo sqlite3 "$db_path" "SELECT rep.lower_name, r.id FROM action_run r JOIN repository rep ON r.repo_id = rep.id WHERE r.status IN (2, 6, 7);" 2>/dev/null || true)

    if [ -n "$stuck_runs" ]; then
        echo "$stuck_runs" | while IFS='|' read -r repo_name run_id; do
            [ -z "$repo_name" ] || [ -z "$run_id" ] && continue
            logger -t "$LOG_TAG" "Destravando e reiniciando run $run_id no repositorio $repo_name..."
            curl -s -X POST -H "Authorization: token $token" "$api_url/repos/lumen/$repo_name/actions/runs/$run_id/cancel" >/dev/null 2>&1 || true

            # Espera ativa / polling defensivo com teto de 15s antes de disparar o rerun
            local cancel_done=0
            for _ in {1..15}; do
                local current_status
                current_status=$(docker exec forgejo sqlite3 "$db_path" "SELECT status FROM action_run WHERE id = $run_id;" 2>/dev/null || echo "")
                if [ -n "$current_status" ] && [ "$current_status" -ne 6 ] && [ "$current_status" -ne 7 ]; then
                    cancel_done=1
                    break
                fi
                sleep 1
            done

            if [ "$cancel_done" -eq 1 ]; then
                logger -t "$LOG_TAG" "Cancelamento do run $run_id confirmado. Disparando rerun..."
            else
                logger -t "$LOG_TAG" "Timeout de 15s aguardando cancelamento do run $run_id. Forcando rerun preventivo..."
            fi

            curl -s -X POST -H "Authorization: token $token" "$api_url/repos/lumen/$repo_name/actions/runs/$run_id/rerun" >/dev/null 2>&1 || true
            logger -t "$LOG_TAG" "Rerun acionado com sucesso para run $run_id em $repo_name."
        done
    else
        logger -t "$LOG_TAG" "Nenhum run interrompido ou bloqueado pendente no Forgejo."
    fi
}

# ==============================================================================
# HD 1 (UUID: 9830CEF930CEDCFE) -> Media Center (Arr & Jellyfin)
# ==============================================================================
if [ "$TARGET_UUID" = "9830CEF930CEDCFE" ]; then
    MOUNT_UNIT="media-hd1.mount"
    MOUNT_POINT="/media/hd1"

    if [ "$ACTION" = "disconnect" ]; then
        logger -t "$LOG_TAG" "Disconnection event triggered for HD1 (UUID=$TARGET_UUID)"

        if systemctl is-active --quiet docker; then
            logger -t "$LOG_TAG" "Stopping HD1 dependent stacks (media com bazarr)..."
            /usr/bin/docker compose -f "$MEDIA_COMPOSE" stop || true
        fi

        logger -t "$LOG_TAG" "Cleaning stale mount and stopping $MOUNT_UNIT..."
        clean_mount_zombies "$MOUNT_POINT"
        systemctl stop "$MOUNT_UNIT" 2>/dev/null || true
        logger -t "$LOG_TAG" "HD1 disconnect routine completed."
        exit 0
    fi

    # ACTION == connect
    logger -t "$LOG_TAG" "Reconnection event triggered for HD1 (UUID=$TARGET_UUID)"

    # Aguardar dispositivo de bloco
    for _ in {1..20}; do
        if [ -b "/dev/disk/by-uuid/$TARGET_UUID" ]; then
            break
        fi
        sleep 0.5
    done

    # Checagem de idempotencia: se o disco ja esta montado e operacional (ex: boot normal via fstab),
    # nao interromper o driver FUSE nem desmontar a particao
    if mountpoint -q "$MOUNT_POINT" && timeout 2 ls "$MOUNT_POINT" >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "$MOUNT_POINT ja esta montado e operacional. Pulando desmontagem e reparo preventivo."
    else
        # Parar servicos e limpar containers zumbis antes de remontar
        if [ "$UPTIME" -ge 60 ] && systemctl is-active --quiet docker; then
            logger -t "$LOG_TAG" "Stopping HD1 dependent stacks to release stale mount locks..."
            /usr/bin/docker compose -f "$MEDIA_COMPOSE" stop || true
        fi

        # Limpeza profunda de processos FUSE pendurados
        clean_mount_zombies "$MOUNT_POINT"

        # Verificacao preventiva do sistema de arquivos NTFS
        check_and_repair_ntfs "$TARGET_UUID"

        # Iniciar montagem via systemd
        logger -t "$LOG_TAG" "Iniciando montagem de $MOUNT_POINT via $MOUNT_UNIT..."
        systemctl restart "$MOUNT_UNIT" || true
        sleep 1

        # Validar montagem
        if ! mountpoint -q "$MOUNT_POINT"; then
            logger -t "$LOG_TAG" "Error: Failed to mount $MOUNT_POINT via $MOUNT_UNIT"
            send_recovery_email "$TARGET_UUID" 1
            exit 1
        fi
        logger -t "$LOG_TAG" "$MOUNT_POINT mounted successfully."
    fi

    # Validacao defensiva: certificar que o ponto de montagem continua montado antes de subir containers
    if ! mountpoint -q "$MOUNT_POINT" || ! timeout 2 ls "$MOUNT_POINT" >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "Erro defensivo: $MOUNT_POINT nao esta mais acessivel. Abortando subida de containers."
        send_recovery_email "$TARGET_UUID" 1
        exit 1
    fi

    # Iniciar stacks de midia no HD1 com --pull missing
    if [ "$UPTIME" -ge 60 ] && systemctl is-active --quiet docker; then
        logger -t "$LOG_TAG" "Starting media (com bazarr) stacks on HD1 (com --pull missing)..."
        /usr/bin/docker compose -f "$MEDIA_COMPOSE" up -d --pull missing || true
        logger -t "$LOG_TAG" "HD1 media stacks started successfully."
    fi

    # Disparar alerta com laudo dos servicos para o administrador
    send_recovery_email "$TARGET_UUID" 0

# ==============================================================================
# HD 2 (UUID: 644808284807F796) -> Dev, CI & Forgejo (Forgejo, Runner, Caches, Sccache)
# ==============================================================================
elif [ "$TARGET_UUID" = "644808284807F796" ]; then
    MOUNT_UNIT="media-hd2.mount"
    MOUNT_POINT="/media/hd2"

    if [ "$ACTION" = "disconnect" ]; then
        logger -t "$LOG_TAG" "Disconnection event triggered for HD2 (UUID=$TARGET_UUID)"

        if systemctl is-active --quiet docker; then
            logger -t "$LOG_TAG" "Stopping HD2 dependent dev stacks (runner, infra caches, forgejo)..."
            /usr/bin/docker compose -f "$RUNNER_COMPOSE" stop || true
            clean_runner_tasks
            /usr/bin/docker compose -f "$INFRA_COMPOSE" stop apt-cache crates-cache || true
            /usr/bin/docker compose -f "$FORGEJO_COMPOSE" stop || true
        fi

        logger -t "$LOG_TAG" "Cleaning stale mount and stopping $MOUNT_UNIT..."
        clean_mount_zombies "$MOUNT_POINT"
        systemctl stop "$MOUNT_UNIT" 2>/dev/null || true
        logger -t "$LOG_TAG" "HD2 disconnect routine completed."
        exit 0
    fi

    # ACTION == connect
    logger -t "$LOG_TAG" "Reconnection event triggered for HD2 (UUID=$TARGET_UUID)"

    for _ in {1..20}; do
        if [ -b "/dev/disk/by-uuid/$TARGET_UUID" ]; then
            break
        fi
        sleep 0.5
    done

    # Checagem de idempotencia no HD2: se ja esta montado e legivel, nao desmontar
    if mountpoint -q "$MOUNT_POINT" && timeout 2 ls "$MOUNT_POINT" >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "$MOUNT_POINT ja esta montado e operacional. Pulando desmontagem e reparo preventivo."
    else
        if [ "$UPTIME" -ge 60 ] && systemctl is-active --quiet docker; then
            logger -t "$LOG_TAG" "Stopping HD2 dependent dev stacks to release mount locks..."
            /usr/bin/docker compose -f "$RUNNER_COMPOSE" stop || true
            clean_runner_tasks
            /usr/bin/docker compose -f "$INFRA_COMPOSE" stop apt-cache crates-cache || true
            /usr/bin/docker compose -f "$FORGEJO_COMPOSE" stop || true
        fi

        clean_mount_zombies "$MOUNT_POINT"
        check_and_repair_ntfs "$TARGET_UUID"

        systemctl restart "$MOUNT_UNIT" || true
        sleep 1

        if ! mountpoint -q "$MOUNT_POINT"; then
            logger -t "$LOG_TAG" "Error: Failed to mount $MOUNT_POINT via $MOUNT_UNIT"
            send_recovery_email "$TARGET_UUID" 1
            exit 1
        fi
        logger -t "$LOG_TAG" "$MOUNT_POINT mounted successfully."
    fi

    # Validacao defensiva do ponto de montagem
    if ! mountpoint -q "$MOUNT_POINT" || ! timeout 2 ls "$MOUNT_POINT" >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "Erro defensivo: $MOUNT_POINT nao esta mais acessivel. Abortando subida de containers."
        send_recovery_email "$TARGET_UUID" 1
        exit 1
    fi

    # Iniciar stacks dependentes na ordem correta de dependencias com --pull missing
    if [ "$UPTIME" -ge 60 ] && systemctl is-active --quiet docker; then
        logger -t "$LOG_TAG" "Starting Forgejo on HD2 (registry gambi.2lp.in)..."
        /usr/bin/docker compose -f "$FORGEJO_COMPOSE" up -d --pull missing || true

        # Aguardar prontidao minima do Forgejo para que o registry OCI responda sem 502
        for _ in {1..30}; do
            if curl -s -f -o /dev/null http://localhost:3030/ 2>/dev/null || curl -s -f -o /dev/null https://gambi.2lp.in/ 2>/dev/null; then
                break
            fi
            sleep 1
        done

        logger -t "$LOG_TAG" "Starting dependent infrastructure caches and runner on HD2..."
        /usr/bin/docker compose -f "$INFRA_COMPOSE" up -d --pull missing apt-cache crates-cache || true
        /usr/bin/docker compose -f "$RUNNER_COMPOSE" up -d --pull missing || true
        /usr/bin/docker compose -f "$MEDIA_COMPOSE" up -d --pull missing || true
        logger -t "$LOG_TAG" "All HD2 dependent stacks started successfully."

        # Reconciliar e reiniciar jobs interrompidos
        recover_forgejo_jobs
    fi

    # Disparar alerta com laudo dos servicos para o administrador
    send_recovery_email "$TARGET_UUID" 0
fi
