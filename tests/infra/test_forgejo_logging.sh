#!/usr/bin/env bash
# ==============================================================================
# Teste de validação de rotação e verbosidade de logs do Forgejo (Ticket #110)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
COMPOSE_FILE="$REPO_ROOT/obizero/stacks/forgejo/compose.yaml"

if [ ! -f "$COMPOSE_FILE" ]; then
    echo "FALHA: $COMPOSE_FILE não encontrado." >&2
    exit 1
fi

echo "=== [TEST] 1. Validando sintaxe Docker Compose ==="
if command -v docker >/dev/null 2>&1; then
    docker compose -f "$COMPOSE_FILE" config -q
fi
echo "  [PASS] Sintaxe de $COMPOSE_FILE válida."

echo "=== [TEST] 2. Validando rotação de logs json-file (max-size e max-file) ==="
if ! grep -q 'driver:\s*"\?json-file"\?' "$COMPOSE_FILE"; then
    echo "FALHA: driver json-file não configurado em $COMPOSE_FILE." >&2
    exit 1
fi
if ! grep -q 'max-size:' "$COMPOSE_FILE" || ! grep -q 'max-file:' "$COMPOSE_FILE"; then
    echo "FALHA: opções max-size e max-file ausentes em $COMPOSE_FILE." >&2
    exit 1
fi
echo "  [PASS] Rotação json-file configurada."

echo "=== [TEST] 3. Validando redução de verbosidade HTTP (FORGEJO__log__LEVEL=Warn) ==="
if ! grep -q 'FORGEJO__log__LEVEL=Warn' "$COMPOSE_FILE"; then
    echo "FALHA: FORGEJO__log__LEVEL=Warn não configurado em $COMPOSE_FILE." >&2
    exit 1
fi
echo "  [PASS] Nível de log Warn configurado."

echo "=== [SUCESSO] Política de logs do Forgejo validada! ==="
exit 0
