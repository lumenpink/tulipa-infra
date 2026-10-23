#!/usr/bin/env bash
# ==============================================================================
# tests/infra/test_forgejo_gambi_theme.sh — Teste do Tema Customizado da Gambi (#34)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
THEME_FILE="$REPO_ROOT/obizero/stacks/forgejo/custom/public/assets/css/theme-gambi.css"

FAILED=0

echo "================================================================="
echo "🧪 [TESTE] Validação do Tema Customizado da Gambi (theme-gambi.css) (#34)"
echo "================================================================="

# 1. Validar existência do arquivo de tema
echo -n "-> 1. Verificando existência de theme-gambi.css... "
if [[ ! -f "$THEME_FILE" ]]; then
    echo "❌ FALHOU: Arquivo $THEME_FILE não encontrado."
    FAILED=1
else
    echo "✅ OK"

    # 2. Validar variáveis essenciais do tema
    echo -n "-> 2. Verificando variáveis canônicas Trava Zine no tema... "
    REQUIRED_VARS=(
        "--is-dark:\s*true"
        "--color-primary:\s*#ff2a85"
        "--color-primary-contrast:\s*#ffffff"
        "--color-secondary:\s*#00f0ff"
        "--color-body:\s*#0d0f12"
        "--color-box-body:\s*#16191f"
        "--color-box-header:\s*#1c2028"
        "--color-border:\s*#282d37"
        "--color-green:\s*#00ff9d"
        "--color-red:\s*#ff3366"
    )

    MISSING=0
    for var in "${REQUIRED_VARS[@]}"; do
        if ! grep -qE -e "$var" "$THEME_FILE"; then
            echo -e "\n   ❌ Ausente: $var"
            MISSING=$((MISSING + 1))
        fi
    done

    if [[ "$MISSING" -eq 0 ]]; then
        echo "✅ OK (Todas as variáveis obrigatórias presentes)"
    else
        echo "❌ FALHOU: $MISSING variável(is) canônica(s) ausente(s)."
        FAILED=1
    fi

    # 3. Validar sintaxe balanceada de chaves CSS
    echo -n "-> 3. Verificando integridade estrutural de chaves CSS... "
    OPEN_BRACES=$(tr -cd '{' < "$THEME_FILE" | wc -c)
    CLOSE_BRACES=$(tr -cd '}' < "$THEME_FILE" | wc -c)
    if [[ "$OPEN_BRACES" -eq "$CLOSE_BRACES" && "$OPEN_BRACES" -gt 0 ]]; then
        echo "✅ OK ($OPEN_BRACES blocos balanceados)"
    else
        echo "❌ FALHOU: Chaves desbalanceadas ({: $OPEN_BRACES, }: $CLOSE_BRACES)"
        FAILED=1
    fi
fi

# ==============================================================================
# 4. Testes de Mutação — Sensibilidade a Regressões
# ==============================================================================
echo -n "-> 4. [MUTAÇÃO 1] Sensibilidade à cor primária ausente ou incorreta... "
TMP_MUT1=$(mktemp)
cat << 'EOF' > "$TMP_MUT1"
:root {
  --color-primary: #123456;
}
EOF
if ! grep -qE -e "--color-primary:\s*#ff2a85" "$TMP_MUT1"; then
    echo "✅ OK (Mutação capturada com sucesso)"
else
    echo "❌ FALHOU: Mutação não foi detectada!"
    FAILED=1
fi
rm -f "$TMP_MUT1"

echo -n "-> 5. [MUTAÇÃO 2] Sensibilidade a chaves desbalanceadas... "
TMP_MUT2=$(mktemp)
cat << 'EOF' > "$TMP_MUT2"
:root { --is-dark: true;
EOF
M2_OPEN=$(tr -cd '{' < "$TMP_MUT2" | wc -c)
M2_CLOSE=$(tr -cd '}' < "$TMP_MUT2" | wc -c)
if [[ "$M2_OPEN" -ne "$M2_CLOSE" ]]; then
    echo "✅ OK (Mutação de sintaxe capturada)"
else
    echo "❌ FALHOU: Mutação de sintaxe passou despercebida!"
    FAILED=1
fi
rm -f "$TMP_MUT2"

echo "================================================================="
if [[ "$FAILED" -ne 0 ]]; then
    echo "💥 TESTES FALHARAM (Esperado na Fase Red do DD-TDD)."
    exit 1
else
    echo "🎉 TODOS OS TESTES E MUTAÇÕES DO TEMA GAMBI PASSARAM!"
    exit 0
fi
