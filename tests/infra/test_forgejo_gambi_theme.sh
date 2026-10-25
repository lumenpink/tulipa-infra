#!/usr/bin/env bash
# ==============================================================================
# tests/infra/test_forgejo_gambi_theme.sh — Teste do Tema Customizado da Gambi (#34)
# Estética: Engenharia de Garagem / Oficina de Código
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CUSTOM_DIR="$REPO_ROOT/obizero/stacks/forgejo/custom"
THEME_FILE="$CUSTOM_DIR/public/assets/css/theme-gambi.css"
LOGO_FILE="$CUSTOM_DIR/public/assets/img/logo.svg"
FAVICON_FILE="$CUSTOM_DIR/public/assets/img/favicon.svg"
LOCALE_FILE="$CUSTOM_DIR/options/locale/locale_pt-BR.ini"
APP_INI="$CUSTOM_DIR/conf/app.ini"
HEADER_TMPL="$CUSTOM_DIR/templates/custom/header.tmpl"
FOOTER_TMPL="$CUSTOM_DIR/templates/custom/footer.tmpl"
FOOTER_CONTENT_TMPL="$CUSTOM_DIR/templates/base/footer_content.tmpl"
HOME_TMPL="$CUSTOM_DIR/templates/home.tmpl"

FAILED=0

echo "================================================================="
echo "🧪 [TESTE] Validação do Tema Oficina de Código da Gambi (#34)"
echo "================================================================="

# 1. Validar existência de todos os arquivos obrigatórios da árvore custom/
echo -n "-> 1. Verificando integridade da árvore de arquivos custom/... "
REQUIRED_FILES=(
    "$THEME_FILE"
    "$LOGO_FILE"
    "$FAVICON_FILE"
    "$LOCALE_FILE"
    "$APP_INI"
    "$HEADER_TMPL"
    "$FOOTER_TMPL"
    "$FOOTER_CONTENT_TMPL"
    "$HOME_TMPL"
)

MISSING_FILES=0
for f in "${REQUIRED_FILES[@]}"; do
    if [[ ! -f "$f" ]]; then
        echo -e "\n   ❌ Arquivo obrigatório ausente: $f"
        MISSING_FILES=$((MISSING_FILES + 1))
    fi
done

if [[ "$MISSING_FILES" -eq 0 ]]; then
    echo "✅ OK (Todos os 9 arquivos obrigatórios presentes)"
else
    echo "❌ FALHOU: $MISSING_FILES arquivo(s) ausente(s)."
    FAILED=1
fi

# 2. Validar variáveis essenciais da paleta de oficina no tema CSS
echo -n "-> 2. Verificando variáveis canônicas de oficina em theme-gambi.css... "
if [[ -f "$THEME_FILE" ]]; then
    REQUIRED_VARS=(
        "--is-dark-theme:\s*true"
        "--color-body:\s*#16161e"
        "--color-box-header:\s*#1f2335"
        "--color-box-body:\s*#1a1b26"
        "--color-footer:\s*#101014"
        "--color-nav-bg:\s*#13141c"
        "--color-secondary:\s*#292e42"
        "--color-secondary-dark:\s*#1f2335"
        "--color-border:\s*#3b4261"
        "--color-primary:\s*#ffd166"
        "--color-primary-contrast:\s*#1a1b26"
        "--color-primary-dark-1:\s*#e0b852"
        "--color-primary-dark-2:\s*#c49f3e"
        "--color-green:\s*#3fb950"
        "--color-red:\s*#f85149"
        "--color-orange:\s*#ff9e64"
        "--color-blue:\s*#7aa2f7"
        "--color-yellow:"
        "--color-thin-green:"
        "--color-thin-red:"
        "--color-thin-yellow:"
        "--fonts-monospace:"
    )

    MISSING_VARS=0
    for var in "${REQUIRED_VARS[@]}"; do
        if ! grep -qE -e "$var" "$THEME_FILE"; then
            echo -e "\n   ❌ Variável CSS ausente ou incorreta: $var"
            MISSING_VARS=$((MISSING_VARS + 1))
        fi
    done

    # Validar modificadores de estilo de oficina (quinas retas, linha da navbar amarela)
    if ! grep -qE -e "border-radius:\s*1px\s*!important" "$THEME_FILE"; then
        echo -e "\n   ❌ Ausente regra de border-radius: 1px !important"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi
    if ! grep -qE -e "border-bottom:\s*2px\s*solid\s*#ffd166\s*!important" "$THEME_FILE"; then
        echo -e "\n   ❌ Ausente regra de navbar com border-bottom: 2px solid #ffd166"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi

    # Validar semáforo de ações e rótulos (verde, amarelo e vermelho)
    if ! grep -qE -e "\.ui\.green\.label" "$THEME_FILE" || ! grep -qE -e "\.ui\.green\.button" "$THEME_FILE"; then
        echo -e "\n   ❌ Ausentes regras para marcadores e botões verdes de sucesso/ação"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi
    if ! grep -qE -e "\.ui\.red\.label" "$THEME_FILE" || ! grep -qE -e "\.ui\.red\.button" "$THEME_FILE"; then
        echo -e "\n   ❌ Ausentes regras para marcadores e botões vermelhos de falha/cancelamento"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi
    if ! grep -qE -e "\.ui\.yellow\.label|\.ui\.orange\.label" "$THEME_FILE"; then
        echo -e "\n   ❌ Ausentes regras para marcadores amarelos/laranja de alerta/atenção"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi
    if grep -Pzo '(?s)\.ui\.label\s*\{[^}]*background' "$THEME_FILE" >/dev/null 2>&1; then
        echo -e "\n   ❌ Encontrado seletor genérico .ui.label com background que atropela cores semânticas"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi

    # Validar ícones de esteira / status de commit (DashboardRepoList)
    if ! grep -qE -e "commit-status.*text\.green|text\.green.*commit-status" "$THEME_FILE"; then
        echo -e "\n   ❌ Ausente regra específica para ícone de esteira verde (sucesso)"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi
    if ! grep -qE -e "commit-status.*text\.red|text\.red.*commit-status" "$THEME_FILE"; then
        echo -e "\n   ❌ Ausente regra específica para ícone de esteira vermelho (falha)"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi
    if ! grep -qE -e "commit-status.*text\.yellow|text\.yellow.*commit-status" "$THEME_FILE"; then
        echo -e "\n   ❌ Ausente regra específica para ícone de esteira amarelo (waiting)"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi
    if ! grep -Pzo '(?s)commit-status[^{]*\{[^}]*opacity:\s*1\s*!important' "$THEME_FILE" >/dev/null 2>&1; then
        echo -e "\n   ❌ Ausente regra de opacidade 100% para ícones de esteira"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi

    # Validar injeção no cabeçalho custom/header.tmpl para bypass de cache
    HEADER_FILE="$CUSTOM_DIR/templates/custom/header.tmpl"
    if ! grep -qE -e "commit-status" "$HEADER_FILE" || ! grep -qE -e "text\.green" "$HEADER_FILE"; then
        echo -e "\n   ❌ header.tmpl não contém injeção direta de estilos de commit-status para bypass de cache"
        MISSING_VARS=$((MISSING_VARS + 1))
    fi

    if [[ "$MISSING_VARS" -eq 0 ]]; then
        echo "✅ OK (Todas as variáveis e modificadores de oficina presentes)"
    else
        echo "❌ FALHOU: $MISSING_VARS variável(is) ausente(s) ou incorreta(s)."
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
else
    echo "❌ FALHOU: $THEME_FILE não existe."
    FAILED=1
fi

# 4. Validar assets vetoriais (SVGs)
echo -n "-> 4. Verificando especificações vetoriais de logo.svg e favicon.svg... "
if [[ -f "$LOGO_FILE" && -f "$FAVICON_FILE" ]]; then
    SVG_ERR=0
    if ! grep -q "gambi" "$LOGO_FILE" || ! grep -q "viewBox=\"0 0 280 60\"" "$LOGO_FILE"; then
        echo -e "\n   ❌ logo.svg não atende aos requisitos de marca e viewBox"
        SVG_ERR=$((SVG_ERR + 1))
    fi
    if ! grep -q "viewBox=\"0 0 32 32\"" "$FAVICON_FILE"; then
        echo -e "\n   ❌ favicon.svg não atende à dimensão canônica 32x32"
        SVG_ERR=$((SVG_ERR + 1))
    fi
    if [[ "$SVG_ERR" -eq 0 ]]; then
        echo "✅ OK"
    else
        echo "❌ FALHOU: $SVG_ERR erro(s) nos arquivos vetoriais."
        FAILED=1
    fi
else
    echo "❌ FALHOU: Arquivos SVG ausentes."
    FAILED=1
fi

# 5. Validar dicionário de termos de oficina (locale_pt-BR.ini)
echo -n "-> 5. Verificando vocabulário de oficina em locale_pt-BR.ini... "
if [[ -f "$LOCALE_FILE" ]]; then
    LOCALE_KEYS=(
        "issues\s*=\s*Enguiços"
        "pull_requests\s*=\s*Remendos Propostos"
        "repo\.commit\s*=\s*Solda \(Commit\)"
        "repo\.commits\s*=\s*Soldas"
        "repo\.diff\s*=\s*Desgaste \(Diff\)"
        "issues\.open_title\s*=\s*Rachaduras Abertas"
        "issues\.closed_title\s*=\s*Resolvido no Arame"
        "pulls\.merge_pull_request\s*=\s*Efetuar Solda Definitiva \(Merge\)"
    )
    MISSING_KEYS=0
    for k in "${LOCALE_KEYS[@]}"; do
        if ! grep -qE -e "$k" "$LOCALE_FILE"; then
            echo -e "\n   ❌ Chave de vocabulário ausente: $k"
            MISSING_KEYS=$((MISSING_KEYS + 1))
        fi
    done
    if [[ "$MISSING_KEYS" -eq 0 ]]; then
        echo "✅ OK"
    else
        echo "❌ FALHOU: $MISSING_KEYS chave(s) de vocabulário ausente(s)."
        FAILED=1
    fi
else
    echo "❌ FALHOU: $LOCALE_FILE não existe."
    FAILED=1
fi

# 6. Validar templates customizados do Forgejo
echo -n "-> 6. Verificando marcação nos templates da forja... "
TMPL_ERR=0
if [[ -f "$HOME_TMPL" ]]; then
    if ! grep -q "REGRAS DA BANCADA" "$HOME_TMPL" || ! grep -q "PERIGO: TENSÃO ELEVADA" "$HOME_TMPL"; then
        echo -e "\n   ❌ home.tmpl não contém seções de oficina esperadas"
        TMPL_ERR=$((TMPL_ERR + 1))
    fi
else
    TMPL_ERR=$((TMPL_ERR + 1))
fi

if [[ -f "$FOOTER_CONTENT_TMPL" ]]; then
    if ! grep -q "Segurando na marreta e no arame" "$FOOTER_CONTENT_TMPL"; then
        echo -e "\n   ❌ footer_content.tmpl não contém assinatura de oficina"
        TMPL_ERR=$((TMPL_ERR + 1))
    fi
    if ! grep -q "est\. 2024" "$FOOTER_CONTENT_TMPL"; then
        echo -e "\n   ❌ footer_content.tmpl não declara ano de fundação 2024 (est. 2024)"
        TMPL_ERR=$((TMPL_ERR + 1))
    fi
    if grep -q "est\. 2026" "$FOOTER_CONTENT_TMPL"; then
        echo -e "\n   ❌ footer_content.tmpl contém ano incorreto 2026 (est. 2026)"
        TMPL_ERR=$((TMPL_ERR + 1))
    fi
else
    TMPL_ERR=$((TMPL_ERR + 1))
fi

if [[ "$TMPL_ERR" -eq 0 ]]; then
    echo "✅ OK"
else
    echo "❌ FALHOU: $TMPL_ERR erro(s) em templates."
    FAILED=1
fi

# ==============================================================================
# 7. Testes de Mutação — Sensibilidade a Regressões
# ==============================================================================
echo -n "-> 7. [MUTAÇÃO 1] Sensibilidade à cor primária ausente ou incorreta... "
TMP_MUT1=$(mktemp)
cat << 'EOF' > "$TMP_MUT1"
:root {
  --color-primary: #123456;
}
EOF
if ! grep -qE -e "--color-primary:\s*#ffd166" "$TMP_MUT1"; then
    echo "✅ OK (Mutação capturada com sucesso)"
else
    echo "❌ FALHOU: Mutação não foi detectada!"
    FAILED=1
fi
rm -f "$TMP_MUT1"

echo -n "-> 8. [MUTAÇÃO 2] Sensibilidade a chaves desbalanceadas... "
TMP_MUT2=$(mktemp)
cat << 'EOF' > "$TMP_MUT2"
:root { --is-dark-theme: true;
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

echo -n "-> 9. [MUTAÇÃO 3] Sensibilidade a termos de oficina ausentes no locale... "
TMP_MUT3=$(mktemp)
cat << 'EOF' > "$TMP_MUT3"
issues = Issues Padrão
EOF
if ! grep -qE -e "issues\s*=\s*Enguiços" "$TMP_MUT3"; then
    echo "✅ OK (Mutação de vocabulário capturada)"
else
    echo "❌ FALHOU: Mutação de vocabulário não detectada!"
    FAILED=1
fi
rm -f "$TMP_MUT3"

echo -n "-> 10. [MUTAÇÃO 4] Sensibilidade a viewBox ausente no logo SVG... "
TMP_MUT4=$(mktemp)
cat << 'EOF' > "$TMP_MUT4"
<svg width="280" height="60"><text>gambi</text></svg>
EOF
if ! grep -q "viewBox=\"0 0 280 60\"" "$TMP_MUT4"; then
    echo "✅ OK (Mutação de dimensão vetorial capturada)"
else
    echo "❌ FALHOU: Mutação de SVG não detectada!"
    FAILED=1
fi
rm -f "$TMP_MUT4"

echo -n "-> 11. [MUTAÇÃO 5] Sensibilidade a ano incorreto (2026) no rodapé... "
TMP_MUT5=$(mktemp)
cat << 'EOF' > "$TMP_MUT5"
<span><strong>gambi</strong> // est. 2026</span>
EOF
if grep -q "est\. 2026" "$TMP_MUT5" && ! grep -q "est\. 2024" "$TMP_MUT5"; then
    echo "✅ OK (Mutação de ano capturada)"
else
    echo "❌ FALHOU: Mutação de ano não detectada!"
    FAILED=1
fi
rm -f "$TMP_MUT5"

echo -n "-> 12. [MUTAÇÃO 6] Sensibilidade a ausência de regras para botões verdes... "
TMP_MUT6=$(mktemp)
cat << 'EOF' > "$TMP_MUT6"
.ui.button { color: #fff; }
EOF
if ! grep -q "\.ui\.green\.button" "$TMP_MUT6"; then
    echo "✅ OK (Mutação de botão semântico capturada)"
else
    echo "❌ FALHOU: Mutação de botão semântico não detectada!"
    FAILED=1
fi
rm -f "$TMP_MUT6"

echo -n "-> 13. [MUTAÇÃO 7] Sensibilidade a ausência de cor para esteiras verdes... "
TMP_MUT7=$(mktemp)
cat << 'EOF' > "$TMP_MUT7"
.commit-status { margin: 0; }
EOF
if ! grep -qE "commit-status.*text\.green" "$TMP_MUT7"; then
    echo "✅ OK (Mutação de esteira verde capturada)"
else
    echo "❌ FALHOU: Mutação de esteira verde não detectada!"
    FAILED=1
fi
rm -f "$TMP_MUT7"

echo -n "-> 14. [MUTAÇÃO 8] Sensibilidade a ausência de bypass de cache em header... "
TMP_MUT8=$(mktemp)
cat << 'EOF' > "$TMP_MUT8"
<link rel="icon" href="favicon.svg">
<style>pre { font-family: monospace; }</style>
EOF
if ! grep -qE "commit-status" "$TMP_MUT8"; then
    echo "✅ OK (Mutação de bypass de cache em header capturada)"
else
    echo "❌ FALHOU: Mutação de bypass de cache em header não detectada!"
    FAILED=1
fi
rm -f "$TMP_MUT8"

echo "================================================================="
if [[ "$FAILED" -ne 0 ]]; then
    echo "💥 TESTES FALHARAM (Esperado na Fase Red do DD-TDD)."
    exit 1
else
    echo "🎉 TODOS OS TESTES E MUTAÇÕES DO TEMA GAMBI PASSARAM!"
    exit 0
fi
