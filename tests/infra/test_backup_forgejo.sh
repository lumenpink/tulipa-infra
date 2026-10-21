#!/usr/bin/env bash
# Teste de validação da rotina de backup do Forgejo
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
BACKUP_SCRIPT="$REPO_ROOT/scripts/backup_forgejo.sh"

echo "=== [TEST] Validando existência e executabilidade do script ==="
if [ ! -x "$BACKUP_SCRIPT" ]; then
    echo "FALHA: Script $BACKUP_SCRIPT não existe ou não tem permissão de execução" >&2
    exit 1
fi

echo "=== [TEST] Executando rotina de backup de teste ==="
TEST_BACKUP_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_BACKUP_DIR"' EXIT

BACKUP_DEST_DIR="$TEST_BACKUP_DIR" bash "$BACKUP_SCRIPT"

LATEST_ARCHIVE=$(find "$TEST_BACKUP_DIR" -name "forgejo-backup-*.tar.gz" | head -n 1)
if [ -z "$LATEST_ARCHIVE" ]; then
    echo "FALHA: Arquivo de backup compactado não foi gerado" >&2
    exit 1
fi

echo "=== [TEST] Validando conteúdo do arquivo compactado ==="
tar -tzf "$LATEST_ARCHIVE" | grep -q "forgejo.db"
tar -tzf "$LATEST_ARCHIVE" | grep -q "app.ini"

echo "=== [TEST] Validando integridade do banco SQLite extraído ==="
EXTRACT_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_BACKUP_DIR" "$EXTRACT_DIR"' EXIT
tar -xzf "$LATEST_ARCHIVE" -C "$EXTRACT_DIR"

DB_STATUS=$(sqlite3 "$EXTRACT_DIR/forgejo.db" "PRAGMA integrity_check;")
if [ "$DB_STATUS" != "ok" ]; then
    echo "FALHA: Integridade do SQLite restaurado falhou ($DB_STATUS)" >&2
    exit 1
fi

echo "=== [TEST] Sucesso! Rotina de backup passou em todas as asserções ==="
exit 0
