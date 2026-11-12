#!/usr/bin/env bash
# ==============================================================================
# sccache-prune.sh - Agente Autônomo de Expurgo Preventivo do Cache do Sccache
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Ticket #68
# ==============================================================================
set -euo pipefail

LOG_TAG="sccache-prune"
SCCACHE_TARGET_DIR="${SCCACHE_TARGET_DIR:-/var/cache/sccache}"

# Janela de retenção por inatividade (dias)
RETENTION_DAYS="${RETENTION_DAYS:-30}"

# Janela máxima de tolerância para travas e temporários órfãos (minutos)
LOCK_TMP_MAX_MINUTES="${LOCK_TMP_MAX_MINUTES:-120}"

# Teto preventivo: 18 GB em KB (18 * 1024 * 1024 = 18874368)
MAX_SIZE_KB="${MAX_SIZE_KB:-18874368}"

# Patamar de estabilização pós-purga: 15 GB em KB (15 * 1024 * 1024 = 15728640)
TARGET_SIZE_KB="${TARGET_SIZE_KB:-15728640}"

log_msg() {
    local level="$1"
    local msg="$2"
    if command -v logger >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "[$level] $msg"
    fi
    echo "[$level] $msg"
}

# 1. Validação do Diretório de Cache
if [ ! -d "$SCCACHE_TARGET_DIR" ]; then
    log_msg "AVISO" "Diretório de cache $SCCACHE_TARGET_DIR não encontrado. Nada a processar."
    exit 0
fi

log_msg "INFO" "Iniciando varredura preventiva de sccache em $SCCACHE_TARGET_DIR..."

# 2. Sanitização de Travas e Temporários Órfãos (> 2 horas)
find "$SCCACHE_TARGET_DIR" -maxdepth 2 -type f \( -name "*.lock" -o -name "*.tmp*" \) -mmin +"$LOCK_TMP_MAX_MINUTES" -delete 2>/dev/null || true

# 3. Purga por Inatividade (Arquivos regulares não acessados nem modificados nos últimos 30 dias)
# Não remove diretórios ou a estrutura base (preserva -type f e -mindepth 2)
find "$SCCACHE_TARGET_DIR" -mindepth 2 -type f -atime +"$RETENTION_DAYS" -mtime +"$RETENTION_DAYS" -delete 2>/dev/null || true

# 4. Controle de Teto Preventivo (High Watermark)
current_size_kb=$(du -sk "$SCCACHE_TARGET_DIR" 2>/dev/null | awk '{print $1}')
log_msg "INFO" "Ocupação atual do sccache: $current_size_kb KB (Teto preventivo: $MAX_SIZE_KB KB)."

if [ "$current_size_kb" -gt "$MAX_SIZE_KB" ]; then
    log_msg "ALERTA" "Ocupação ($current_size_kb KB) excedeu o teto preventivo ($MAX_SIZE_KB KB). Purgando artefatos mais antigos..."

    # Listar arquivos ordenados por data de modificação mais antiga (tempo, tamanho em KB, caminho)
    while IFS=' ' read -r _ fsize fpath; do
        [ -z "$fpath" ] && continue
        [ -f "$fpath" ] || continue

        rm -f "$fpath" 2>/dev/null || true
        current_size_kb=$((current_size_kb - fsize))

        if [ "$current_size_kb" -le "$TARGET_SIZE_KB" ]; then
            log_msg "INFO" "Patamar alvo atingido ($current_size_kb KB <= $TARGET_SIZE_KB KB). Purga LRU concluída."
            break
        fi
    done < <(find "$SCCACHE_TARGET_DIR" -mindepth 2 -type f -printf '%T@ %k %p\n' 2>/dev/null | sort -n)
fi

log_msg "INFO" "Expurgo preventivo do sccache concluído com sucesso."
exit 0
