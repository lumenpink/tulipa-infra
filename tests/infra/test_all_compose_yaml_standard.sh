#!/usr/bin/env bash
# ==============================================================================
# Teste hermetico de padronizacao compose.yaml em toda a frota (#122)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

FAILED=0

echo "=== [TEST] 1. Validando ausencia de compose.yml e docker-compose.yml ==="
for node in obione obitwo obizero; do
    LEGACY_FILES=$(find "$REPO_ROOT/$node/stacks" -maxdepth 2 -type f \( -name "compose.yml" -o -name "docker-compose.yml" \) || true)
    if [ -n "$LEGACY_FILES" ]; then
        echo "FALHA: Arquivos Compose legados em $node/stacks:" >&2
        echo "$LEGACY_FILES" >&2
        FAILED=1
    fi
done

echo "=== [TEST] 2. Validando presenca de compose.yaml em todas as stacks ==="
for node in obione obitwo obizero; do
    for d in "$REPO_ROOT/$node/stacks"/*/; do
        [ -d "$d" ] || continue
        if [ ! -f "${d}compose.yaml" ]; then
            echo "FALHA: Stack ${d#$REPO_ROOT/} nao possui compose.yaml." >&2
            FAILED=1
        fi
    done
done

echo "=== [TEST] 3. Validando ausencia da chave obsoleta 'version:' ==="
if grep -rnE '^version:' "$REPO_ROOT"/obi*/stacks/*/compose.yaml 2>/dev/null; then
    echo "FALHA: Chave obsoleta 'version:' encontrada." >&2
    FAILED=1
fi

echo "=== [TEST] 4. Validando referencias em instaladores e testes ==="
if grep -n "compose\.yml" "$REPO_ROOT/obione/install_obione.sh" "$REPO_ROOT/obitwo/install_obitwo.sh" 2>/dev/null; then
    echo "FALHA: Referencia a compose.yml ainda presente em install_obione.sh ou install_obitwo.sh." >&2
    FAILED=1
fi

if grep -rnE "(obione|obitwo)/stacks/[^\"']*/compose\.yml" "$REPO_ROOT/tests/" 2>/dev/null; then
    echo "FALHA: Referencia a compose.yml de obione/obitwo ainda presente em tests/." >&2
    FAILED=1
fi

exit "$FAILED"
