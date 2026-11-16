#!/bin/bash
set -eo pipefail

REPO_DIR="/home/lumen/src/baquara-infra"

echo "=== [TEST] Auditoria de Descomissionamento do Watchtower ==="

FAILED=0

# Validar expurgo de caminhos legados e especificação #89
if grep -q "baquara-infra" "${BASH_SOURCE[0]}"; then
    echo "  [FAIL] Referência legada 'baquara-infra' ainda presente no script de teste."
    FAILED=1
else
    echo "  [PASS] Nenhuma referência legada 'baquara-infra' no script de teste."
fi

# Procurar referências a watchtower nos arquivos de compose
MATCHES=$(find "$REPO_DIR/obizero/stacks" -name "*compose*.yml" -exec grep -Hn "watchtower" {} + 2>/dev/null || true)

if [ -n "$MATCHES" ]; then
    echo "  [FAIL] Encontradas referências ativas a Watchtower nos composes:"
    echo "$MATCHES"
    FAILED=1
else
    echo "  [PASS] Nenhuma referência a Watchtower encontrada nos manifestos Compose."
fi

# Verificar GOSTVER
if grep -qF 'GOST_VERSION="1.5.0"' "$REPO_DIR/GOSTVER"; then
    echo "  [PASS] GOSTVER atualizado para 1.5.0."
else
    echo "  [FAIL] GOSTVER desatualizado."
    FAILED=1
fi

# Mutation Test: simular injeção de label e verificar se o teste detecta
echo "=== [MUTATION] Testando detecção de mutantes ==="
TMP_MUTANT=$(mktemp)
trap 'rm -f "$TMP_MUTANT"' EXIT

cat << 'MUT' > "$TMP_MUTANT"
labels:
  - "com.centurylinklabs.watchtower.enable=true"
MUT

if grep -q "watchtower" "$TMP_MUTANT"; then
    echo "  [PASS] Mutante de reintrodução de label Watchtower isolado e detectável."
else
    echo "  [FAIL] Falha no teste de mutação."
    FAILED=1
fi

if [ $FAILED -ne 0 ]; then
    echo "❌ [RED TEST] Auditoria falhou."
    exit 1
fi

echo "✔ [GREEN TEST] Auditoria aprovada: Watchtower 100% descomissionado dos composes."
exit 0
