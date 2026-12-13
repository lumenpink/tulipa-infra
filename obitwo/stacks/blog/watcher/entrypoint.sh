#!/usr/bin/env bash
set -e

CONFIG_DIR="${CONFIG_DIR:-/config}"
LOG_DIR="${LOGS_DIR:-/logs}"
CONTENT_DIR="${CONTENT_DIR:-/content}"
LOG_FILE="$LOG_DIR/sync.log"
MAX_LOG_SIZE=1048576 # 1 MB
CHECK_INTERVAL="${CHECK_INTERVAL:-60}"
IDLE_MINUTES="${IDLE_MINUTES:-15}"

cd "$CONTENT_DIR"

# Variáveis e configurações principais
SYNCTHING_API_KEY="${SYNCTHING_API_KEY:-$API_KEY}"
SYNCTHING_URL="${SYNCTHING_URL:-http://syncthing:8384}"
RCLONE_TARGET="${RCLONE_TARGET:-gdrive:target}"
RCLONE_CONFIG_FILE="${RCLONE_CONFIG_FILE:-$CONFIG_DIR/rclone.conf}"
SYNC_DIR="$CONTENT_DIR"
P2P_NOTIFY_HOST="${P2P_NOTIFY_HOST:-}"
P2P_NOTIFY_USER="${P2P_NOTIFY_USER:-lumen}"
P2P_NOTIFY_CMD="${P2P_NOTIFY_CMD:-/home/lumen/.local/bin/publish_p2p.sh}"

# Configurações do Git
git config --global --add safe.directory "$CONTENT_DIR"
git config user.name "${GIT_USER_NAME:-Auto Sync Watcher}"
git config user.email "${GIT_USER_EMAIL:-auto@watcher.sync}"
git config push.autoSetupRemote true

log_msg() {
    echo "$(date +'%Y-%m-%d %H:%M:%S') $1" | tee -a "$LOG_FILE"
}

rotate_logs() {
    if [ -f "$LOG_FILE" ]; then
        LOG_SIZE=$(stat -c%s "$LOG_FILE" 2>/dev/null || stat -f%z "$LOG_FILE" 2>/dev/null || echo 0)
        if [ "$LOG_SIZE" -gt "$MAX_LOG_SIZE" ]; then
            mv "$LOG_FILE.3" "$LOG_FILE.4" 2>/dev/null || true
            mv "$LOG_FILE.2" "$LOG_FILE.3" 2>/dev/null || true
            mv "$LOG_FILE.1" "$LOG_FILE.2" 2>/dev/null || true
            mv "$LOG_FILE" "$LOG_FILE.1" 2>/dev/null || true
            log_msg "[INFO] Log rotacionado."
        fi
    fi
}

# Controle de estado para garantir retomada do Syncthing
IS_PAUSED=0

pause_syncthing() {
    if [ -n "$SYNCTHING_API_KEY" ]; then
        curl -s -X POST -H "X-API-Key: $SYNCTHING_API_KEY" "$SYNCTHING_URL/rest/system/pause" >> "$LOG_FILE" 2>&1 || true
        IS_PAUSED=1
    fi
}

resume_syncthing() {
    if [ -n "$SYNCTHING_API_KEY" ] && [ "$IS_PAUSED" -eq 1 ]; then
        curl -s -X POST -H "X-API-Key: $SYNCTHING_API_KEY" "$SYNCTHING_URL/rest/system/resume" >> "$LOG_FILE" 2>&1 || true
        IS_PAUSED=0
    fi
}

# Garante a retomada do Syncthing caso o container seja derrubado no meio do processo
trap 'resume_syncthing; exit 0' INT TERM EXIT

log_msg "[INFO] Daemon de monitoramento ativo em $CONTENT_DIR (intervalo: ${CHECK_INTERVAL}s, respiro: ${IDLE_MINUTES}m)"

# --- LOOP PRINCIPAL ---
while true; do
    /config/sync_meta.sh 2>/dev/null || true
    rotate_logs

    # 1. Verifica se há alterações pendentes
    if [ -n "$(git status --porcelain)" ]; then

        # 2. Verifica se algum arquivo ainda foi editado nos últimos N minutos
        # Exclui pastas operacionais (.git, .stfolder, .trash) para evitar falsos positivos
        ARQUIVOS_RECENTES=$(find .             -not -path '*/.*'             -not -path './.stfolder*'             -not -path './.stversions*'             -type f -mmin -"$IDLE_MINUTES" 2>/dev/null | wc -l)

        if [ "$ARQUIVOS_RECENTES" -gt 0 ]; then
            # Arquivos em edição: aguarda a próxima janela
            sleep "$CHECK_INTERVAL"
            continue
        fi

        log_msg "[INFO] Alterações estáveis detectadas (+${IDLE_MINUTES}m sem edição). Pausando Syncthing..."
        pause_syncthing

        # Execução das tarefas críticas
        (
            set -e
            log_msg "[INFO] Gravando alterações no Git..."
            git add . >> "$LOG_FILE" 2>&1
            git commit -m "Auto-commit: $(date +'%Y-%m-%d %H:%M:%S')" >> "$LOG_FILE" 2>&1

            log_msg "[INFO] Executando Git Push..."
            git push -u origin HEAD >> "$LOG_FILE" 2>&1 || git push >> "$LOG_FILE" 2>&1

            log_msg "[INFO] Executando Rclone Sync..."
            RCLONE_CMD=(rclone sync "$SYNC_DIR" "$RCLONE_TARGET"
                --exclude ".git/**"
                --exclude ".gitignore"
                --exclude ".stfolder/**"
                --exclude ".stversions/**"
                --exclude ".stignore"
                --exclude "*.sync-conflict-*"
                --exclude "*.conflict[1-9]*"
                --exclude ".obsidian/**"
                --exclude "sync/**"
                --exclude ".log/**"
                --fast-list
                --transfers 4
                --checkers 4
            )

            # Anexa arquivo de configuração caso exista
            if [ -f "$RCLONE_CONFIG_FILE" ]; then
                RCLONE_CMD+=(--config "$RCLONE_CONFIG_FILE")
            fi

            "${RCLONE_CMD[@]}" >> "$LOG_FILE" 2>&1
            log_msg "[SUCESSO] Sincronização via Rclone concluída."

            # Disparo do webhook para build do blog (se configurado)
            if [ -n "$WEBHOOK_URL" ]; then
                log_msg "[INFO] Disparando webhook de rebuild..."
                curl -s -X POST "$WEBHOOK_URL" >> "$LOG_FILE" 2>&1 || log_msg "[AVISO] Falha ao acionar webhook."
            fi

            # Disparo da publicação P2P (IPFS + DNSLink) no obizero via Tailscale
            if [ -n "$P2P_NOTIFY_HOST" ]; then
                log_msg "[INFO] Notificando $P2P_NOTIFY_HOST para publicação P2P (IPFS & DNSLink)..."
                ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 "${P2P_NOTIFY_USER}@${P2P_NOTIFY_HOST}" "$P2P_NOTIFY_CMD" >> "$LOG_FILE" 2>&1 || log_msg "[AVISO] Falha ao acionar publicação P2P no $P2P_NOTIFY_HOST."
            fi
        ) || log_msg "[ERRO] Falha durante a rotina de commit/push/rclone/p2p."

        # Retoma o Syncthing imediatamente ao fim do ciclo
        resume_syncthing
        log_msg "[INFO] Syncthing liberado. Ciclo finalizado."
    fi

    sleep "$CHECK_INTERVAL"
done
