#!/bin/bash
set -euo pipefail

# Teste de conformidade: descarte de bad headers no Amavis do Docker Mailserver
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
AMAVIS_CF="$REPO_ROOT/obizero/stacks/mail/static/dms/config/amavis.cf"

echo "-> Verificando presença e configuração de amavis.cf..."
if [ ! -f "$AMAVIS_CF" ]; then
    echo "ERRO: Arquivo $AMAVIS_CF não existe!"
    exit 1
fi

if ! grep -q '\$final_bad_header_destiny[[:space:]]*=[[:space:]]*D_DISCARD;' "$AMAVIS_CF"; then
    echo "ERRO: amavis.cf não define \$final_bad_header_destiny = D_DISCARD;"
    exit 1
fi

echo "✅ [PASS] amavis.cf configurado corretamente com D_DISCARD."

echo "-> Testando mutação: rejeitar caso final_bad_header_destiny não seja D_DISCARD..."
TMP_MUTANT=$(mktemp)
sed 's/D_DISCARD/D_BOUNCE/g' "$AMAVIS_CF" > "$TMP_MUTANT"
if grep -q '\$final_bad_header_destiny[[:space:]]*=[[:space:]]*D_DISCARD;' "$TMP_MUTANT"; then
    echo "ERRO: Mutante D_BOUNCE passou indevidamente!"
    rm -f "$TMP_MUTANT"
    exit 1
fi
rm -f "$TMP_MUTANT"
echo "✅ [PASS] Mutante D_BOUNCE neutralizado."
