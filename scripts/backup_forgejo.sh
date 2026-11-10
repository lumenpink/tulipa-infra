#!/usr/bin/env bash
# Baquara Homelab: Rotina Resiliente de Backup do Forgejo para o SSD Interno
# Realiza snapshot a quente do SQLite e compacta configs com retenção de 7 dias.
# Suporta injeção de FORGEJO_DIR e BACKUP_DEST_DIR para isolamento e testes herméticos.

set -euo pipefail

if [ -n "${FORGEJO_DB:-}" ]; then
    # FORGEJO_DB explicitamente configurado via ambiente
    :
elif [ -n "${FORGEJO_DIR:-}" ] && [ -f "$FORGEJO_DIR/data/forgejo.db" ]; then
    FORGEJO_DB="$FORGEJO_DIR/data/forgejo.db"
elif [ -f "/srv/forgejo-db/forgejo.db" ]; then
    FORGEJO_DB="/srv/forgejo-db/forgejo.db"
else
    FORGEJO_DB="${FORGEJO_DIR:-/media/hd2/forgejo}/data/forgejo.db"
fi

FORGEJO_DIR="${FORGEJO_DIR:-/media/hd2/forgejo}"
FORGEJO_CONF="${FORGEJO_CONF:-$FORGEJO_DIR/custom/conf/app.ini}"
BACKUP_DEST_DIR="${BACKUP_DEST_DIR:-/home/lumen/.local/share/forgejo-backup}"
RETENTION_DAYS="${RETENTION_DAYS:-7}"

# 1. Validação de montagem do disco e existência da base
if [ ! -f "$FORGEJO_DB" ]; then
    echo "[ERRO] Banco de dados $FORGEJO_DB não encontrado. Verifique se o SSD (/srv/forgejo-db) ou o HD2 ($FORGEJO_DIR) está acessível!" >&2
    exit 1
fi

mkdir -p "$BACKUP_DEST_DIR"

TIMESTAMP=$(date +"%Y-%m-%d_%H%M%S")
TEMP_WORK_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_WORK_DIR"' EXIT

ARCHIVE_NAME="forgejo-backup-${TIMESTAMP}.tar.gz"
DEST_ARCHIVE="$BACKUP_DEST_DIR/$ARCHIVE_NAME"

echo "[*] Iniciando snapshot a quente do SQLite..."
sqlite3 "$FORGEJO_DB" ".backup '$TEMP_WORK_DIR/forgejo.db'"

if [ -f "$FORGEJO_CONF" ]; then
    cp "$FORGEJO_CONF" "$TEMP_WORK_DIR/app.ini"
fi

echo "[*] Compactando snapshot..."
tar -czf "$DEST_ARCHIVE" -C "$TEMP_WORK_DIR" .

echo "[+] Backup concluído com sucesso: $DEST_ARCHIVE ($(du -h "$DEST_ARCHIVE" | cut -f1))"

# 2. Rotação: manter apenas os últimos N dias no SSD
echo "[*] Executando rotação de backups (retenção: ${RETENTION_DAYS} dias)..."
find "$BACKUP_DEST_DIR" -name "forgejo-backup-*.tar.gz" -mtime +"$RETENTION_DAYS" -exec rm -f {} + 2>/dev/null || true

echo "[+] Limpeza concluída. Espaço atual ocupado em $BACKUP_DEST_DIR: $(du -sh "$BACKUP_DEST_DIR" | cut -f1)"
exit 0
