#!/usr/bin/env bash
# Teste de validação da rotina de backup do Forgejo (Hermético e Resiliente)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
BACKUP_SCRIPT="$REPO_ROOT/scripts/backup_forgejo.sh"

echo "=== [TEST] Validando existência e executabilidade do script ==="
if [ ! -x "$BACKUP_SCRIPT" ]; then
    echo "FALHA: Script $BACKUP_SCRIPT não existe ou não tem permissão de execução" >&2
    exit 1
fi

echo "=== [TEST] Validando aborto com erro quando o banco não existe (caminho de falha) ==="
MOCK_EMPTY_DIR=$(mktemp -d)
trap 'rm -rf "$MOCK_EMPTY_DIR"' EXIT

set +e
ERR_OUTPUT=$(FORGEJO_DIR="$MOCK_EMPTY_DIR" bash "$BACKUP_SCRIPT" 2>&1)
EXIT_CODE=$?
set -e

if [ "$EXIT_CODE" -eq 0 ]; then
    echo "FALHA: O script deveria ter abortado quando o banco não existe" >&2
    exit 1
fi

if ! echo "$ERR_OUTPUT" | grep -q "não encontrado"; then
    echo "FALHA: Mensagem de erro esperada não foi emitida: $ERR_OUTPUT" >&2
    exit 1
fi

echo "=== [TEST] Executando rotina de backup com fixture SQLite hermética ==="
MOCK_FORGEJO_DIR=$(mktemp -d)
TEST_BACKUP_DIR=$(mktemp -d)
EXTRACT_DIR=$(mktemp -d)
trap 'rm -rf "$MOCK_EMPTY_DIR" "$MOCK_FORGEJO_DIR" "$TEST_BACKUP_DIR" "$EXTRACT_DIR"' EXIT

mkdir -p "$MOCK_FORGEJO_DIR/data" "$MOCK_FORGEJO_DIR/custom/conf"
sqlite3 "$MOCK_FORGEJO_DIR/data/forgejo.db" "CREATE TABLE repository (id INTEGER PRIMARY KEY, name TEXT); INSERT INTO repository VALUES (1, 'mock-repo');"
echo "[database]" > "$MOCK_FORGEJO_DIR/custom/conf/app.ini"
echo "DB_TYPE = sqlite3" >> "$MOCK_FORGEJO_DIR/custom/conf/app.ini"

FORGEJO_DIR="$MOCK_FORGEJO_DIR" BACKUP_DEST_DIR="$TEST_BACKUP_DIR" bash "$BACKUP_SCRIPT"

LATEST_ARCHIVE=$(find "$TEST_BACKUP_DIR" -name "forgejo-backup-*.tar.gz" | head -n 1)
if [ -z "$LATEST_ARCHIVE" ]; then
    echo "FALHA: Arquivo de backup compactado não foi gerado" >&2
    exit 1
fi

echo "=== [TEST] Validando conteúdo do arquivo compactado ==="
tar -tzf "$LATEST_ARCHIVE" | grep -q "forgejo.db"
tar -tzf "$LATEST_ARCHIVE" | grep -q "app.ini"

echo "=== [TEST] Validando integridade do banco SQLite extraído ==="
tar -xzf "$LATEST_ARCHIVE" -C "$EXTRACT_DIR"

DB_STATUS=$(sqlite3 "$EXTRACT_DIR/forgejo.db" "PRAGMA integrity_check;")
if [ "$DB_STATUS" != "ok" ]; then
    echo "FALHA: Integridade do SQLite restaurado falhou ($DB_STATUS)" >&2
    exit 1
fi

MOCK_VAL=$(sqlite3 "$EXTRACT_DIR/forgejo.db" "SELECT name FROM repository WHERE id=1;")
if [ "$MOCK_VAL" != "mock-repo" ]; then
    echo "FALHA: Dados da fixture SQLite não foram restaurados corretamente ($MOCK_VAL)" >&2
    exit 1
fi

echo "=== [TEST] Sucesso! Rotina de backup passou em todas as asserções ==="
exit 0
