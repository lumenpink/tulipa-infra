#!/usr/bin/env bash
# ==============================================================================
# Teste hermético de padronização compose.yaml em obizero/stacks (Ticket #103)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
STACKS_DIR="$REPO_ROOT/obizero/stacks"

echo "=== [TEST] 1. Validando ausência de compose.yml e docker-compose.yml em obizero/stacks ==="
LEGACY_FILES=$(find "$STACKS_DIR" -maxdepth 2 -type f \( -name "compose.yml" -o -name "docker-compose.yml" \) || true)
if [ -n "$LEGACY_FILES" ]; then
    echo "FALHA: Encontrados arquivos Compose com nome legado:" >&2
    echo "$LEGACY_FILES" >&2
    exit 1
fi

echo "=== [TEST] 2. Validando presença de compose.yaml em todas as stacks ==="
for d in "$STACKS_DIR"/*/; do
    if [ ! -f "${d}compose.yaml" ]; then
        echo "FALHA: Stack $d não possui compose.yaml." >&2
        exit 1
    fi
done

echo "=== [TEST] 3. Validando ausência da chave obsoleta 'version:' ==="
if grep -rnE '^version:' "$STACKS_DIR"/*/compose.yaml; then
    echo "FALHA: Chave obsoleta 'version:' encontrada em obizero/stacks/*/compose.yaml." >&2
    exit 1
fi

echo "=== [TEST] 4. Validando referências em scripts/ ==="
if grep -rn "obizero/stacks/.*/compose\.yml" "$REPO_ROOT/scripts/"; then
    echo "FALHA: Referência a compose.yml ainda presente em scripts/." >&2
    exit 1
fi

echo "=== [PASS] Todos os testes de padronização compose.yaml passaram ==="
