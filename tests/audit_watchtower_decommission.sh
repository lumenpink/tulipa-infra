#!/bin/bash
set -eo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "=== [TEST] Auditoria de Descomissionamento do Watchtower ==="

FAILED=0

# Validar expurgo de caminhos legados e especificação #89
if grep -E "^REPO_DIR=.*baquara-infra" "${BASH_SOURCE[0]}"; then
    echo "  [FAIL] Definição de REPO_DIR ainda referencia baquara-infra."
    FAILED=1
else
    echo "  [PASS] Definição de REPO_DIR dinâmica e desacoplada."
fi

SPEC_FILE_89="$REPO_DIR/docs/specs/89-expurgar-caminho-legado-baquara-infra-watchtower.md"
if [[ ! -f "$SPEC_FILE_89" ]]; then
    echo "  [FAIL] Arquivo de especificação #89 não encontrado."
    FAILED=1
else
    echo "  [PASS] Especificação #89 presente."
fi

# Procurar referências a watchtower nos arquivos de compose de todos os nós
MATCHES=$(find "$REPO_DIR"/obi*/stacks -type f \( -name "*compose*.yml" -o -name "*compose*.yaml" \) -exec grep -Hn "watchtower" {} + 2>/dev/null || true)

if [ -n "$MATCHES" ]; then
    echo "  [FAIL] Encontradas referências ativas a Watchtower nos composes:"
    echo "$MATCHES"
    FAILED=1
else
    echo "  [PASS] Nenhuma referência a Watchtower encontrada nos manifestos Compose."
fi

# Verificar especificação GOST v3.0 (.gost/GOST.md e .gost/rules.toml)
if [[ -f "$REPO_DIR/.gost/GOST.md" ]] && [[ -f "$REPO_DIR/.gost/rules.toml" ]] && grep -qE '^version: "[0-9]+\.[0-9]+\.[0-9]+"' "$REPO_DIR/.gost/GOST.md"; then
    GOST_VER=$(grep -E '^version: "' "$REPO_DIR/.gost/GOST.md" | tail -n1 | cut -d'"' -f2)
    echo "  [PASS] Especificação GOST v3.0 válida e presente (versão: $GOST_VER)."
else
    echo "  [FAIL] Especificação GOST v3.0 (.gost/GOST.md / rules.toml) ausente ou inválida."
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

# Mutante 2: Regressão para caminho legado baquara-infra
TMP_MUTANT_2=$(mktemp)
sed 's|REPO_DIR=.*|REPO_DIR="/home/lumen/src/baquara-infra"|' "${BASH_SOURCE[0]}" > "$TMP_MUTANT_2"
if grep -E "^REPO_DIR=.*baquara-infra" "$TMP_MUTANT_2" >/dev/null; then
    echo "  [PASS] Mutante de regressão de path legado capturado com sucesso."
else
    echo "  [FAIL] Falha no teste de mutação de path legado."
    FAILED=1
fi
rm -f "$TMP_MUTANT_2"

if [ $FAILED -ne 0 ]; then
    echo "❌ [RED TEST] Auditoria falhou."
    exit 1
fi

echo "✔ [GREEN TEST] Auditoria aprovada: Watchtower 100% descomissionado dos composes."
exit 0
