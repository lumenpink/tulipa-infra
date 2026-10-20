#!/bin/bash
set -eo pipefail

REPO_DIR="/home/lumen/src/baquara-infra"

echo "=== [TEST] Auditoria de Descomissionamento do Watchtower ==="

FAILED=0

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

if [ $FAILED -ne 0 ]; then
    echo "❌ [RED TEST] Auditoria falhou: Watchtower ainda presente nos manifestos."
    exit 1
fi

echo "✔ [GREEN TEST] Auditoria aprovada: Watchtower 100% descomissionado dos composes."
exit 0
