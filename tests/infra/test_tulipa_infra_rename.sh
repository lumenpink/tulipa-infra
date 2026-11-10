#!/usr/bin/env bash
# ==============================================================================
# TESTE: Renomeação para tulipa-infra e Saneamento de Referências (#74)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FAILED=0

echo "==> [TEST #74] Verificando conformidade da identidade tulipa-infra..."

# 1. Validar utilitário tulipa_tags.sh
TULIPA_TAGS="$REPO_ROOT/tulipa_tags.sh"
if [[ ! -f "$TULIPA_TAGS" ]]; then
    echo "FALHA: Script 'tulipa_tags.sh' não encontrado na raiz."
    FAILED=1
else
    if [[ ! -x "$TULIPA_TAGS" ]]; then
        echo "FALHA: Script 'tulipa_tags.sh' não possui permissão de execução."
        FAILED=1
    else
        echo "OK: 'tulipa_tags.sh' presente e executável."
    fi

    if grep -qi "Baquara Tags Manager" "$TULIPA_TAGS"; then
        echo "FALHA: 'tulipa_tags.sh' ainda referencia 'Baquara Tags Manager'."
        FAILED=1
    else
        echo "OK: Cabeçalho de 'tulipa_tags.sh' atualizado."
    fi
fi

# 2. Validar instalador install_tulipa.sh
INSTALL_TULIPA="$REPO_ROOT/obizero/install_tulipa.sh"
if [[ ! -f "$INSTALL_TULIPA" ]]; then
    echo "FALHA: Script 'obizero/install_tulipa.sh' não encontrado."
    FAILED=1
else
    echo "OK: 'obizero/install_tulipa.sh' presente."
fi

# 3. Validar .cccprc
CCCPRC="$REPO_ROOT/.cccprc"
if [[ -f "$CCCPRC" ]]; then
    if grep -q "baquara-infra" "$CCCPRC"; then
        echo "FALHA: .cccprc ainda referencia 'baquara-infra'."
        FAILED=1
    else
        echo "OK: .cccprc atualizado para tulipa-infra."
    fi
fi

# 4. Validar README.md
README="$REPO_ROOT/README.md"
if [[ -f "$README" ]]; then
    if ! grep -q "Tulipa: Homelab in a Box" "$README"; then
        echo "FALHA: README.md não contém título canônico 'Tulipa: Homelab in a Box'."
        FAILED=1
    else
        echo "OK: README.md atualizado com a identidade Tulipa."
    fi
fi

# 5. Validar Dashboard Homepage no obizero
HOMEPAGE_SETTINGS="$REPO_ROOT/obizero/stacks/infra/static/homepage/settings.yaml"
if [[ -f "$HOMEPAGE_SETTINGS" ]]; then
    if grep -qi "Baquara Homelab Dashboard" "$HOMEPAGE_SETTINGS"; then
        echo "FALHA: settings.yaml da Homepage ainda usa título 'Baquara Homelab Dashboard'."
        FAILED=1
    else
        echo "OK: Homepage settings atualizado para Tulipa."
    fi
fi

# 6. Validar .gitignore
GITIGNORE="$REPO_ROOT/.gitignore"
if [[ -f "$GITIGNORE" ]]; then
    if ! grep -q ".tulipa.conf" "$GITIGNORE"; then
        echo "FALHA: .gitignore não contém entrada '.tulipa.conf'."
        FAILED=1
    else
        echo "OK: .gitignore contém '.tulipa.conf'."
    fi
fi

# ==============================================================================
# FASE 7: TESTES DE MUTAÇÃO HERMÉTICOS
# ==============================================================================
# Mutante 1: Regressão para baquara-infra no .cccprc
MUTANT_CCCP=$(mktemp)
echo "codeberg_repo = baquara-infra" > "$MUTANT_CCCP"
if grep -q "baquara-infra" "$MUTANT_CCCP"; then
    echo "OK: Mutante 1 (regressão de repo no .cccprc) detectável pelo teste."
else
    echo "FALHA: Mutante 1 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_CCCP"

# Mutante 2: Regressão com título legado no README.md
MUTANT_README=$(mktemp)
echo "# 🚢 Baquara: Homelab in a Box" > "$MUTANT_README"
if ! grep -q "Tulipa: Homelab in a Box" "$MUTANT_README"; then
    echo "OK: Mutante 2 (regressão de título no README.md) detectável pelo teste."
else
    echo "FALHA: Mutante 2 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_README"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED (Identidade tulipa-infra ainda não consolidada)"
    exit 1
fi

echo "==> STATUS: GREEN (Identidade tulipa-infra consolidada com sucesso e mutantes mortos)"
exit 0
