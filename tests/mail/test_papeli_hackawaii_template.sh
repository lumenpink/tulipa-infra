#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Validação do Template Fixo Hackawaii no Papéli
# Ticket: #40
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

PAPELI_TOML="$REPO_ROOT/obizero/stacks/mail/static/papeli/papeli.toml"
TEMPLATE_FILE="$REPO_ROOT/obizero/stacks/mail/static/papeli/templates/hackawaii.mjml"
TYPO_FILE="$REPO_ROOT/obizero/stacks/mail/static/papeli/templates/hackawii.mjml"

assert_file_exists() {
    local file="$1"
    local desc="$2"

    if [ -f "$file" ]; then
        echo "  [OK] $desc"
    else
        echo "  [ERRO] $desc (arquivo não encontrado: $file)"
        ERRORS=$((ERRORS + 1))
    fi
}

assert_file_not_exists() {
    local file="$1"
    local desc="$2"

    if [ ! -f "$file" ]; then
        echo "  [OK] $desc"
    else
        echo "  [ERRO] $desc (arquivo inesperado encontrado: $file)"
        ERRORS=$((ERRORS + 1))
    fi
}

assert_regex() {
    local file="$1"
    local pattern="$2"
    local desc="$3"

    if [ ! -f "$file" ]; then
        echo "  [ERRO] Arquivo não encontrado: $file"
        ERRORS=$((ERRORS + 1))
        return
    fi

    if grep -Eq "$pattern" "$file"; then
        echo "  [OK] $desc"
    else
        echo "  [ERRO] $desc (padrão '$pattern' não encontrado em $file)"
        ERRORS=$((ERRORS + 1))
    fi
}

assert_regex_not() {
    local file="$1"
    local pattern="$2"
    local desc="$3"

    if [ ! -f "$file" ]; then
        echo "  [ERRO] Arquivo não encontrado: $file"
        ERRORS=$((ERRORS + 1))
        return
    fi

    if grep -Eq "$pattern" "$file"; then
        echo "  [ERRO] $desc (padrão indesejado '$pattern' encontrado em $file)"
        ERRORS=$((ERRORS + 1))
    else
        echo "  [OK] $desc"
    fi
}

echo "==> [TEST] Verificando existência e integridade do template hackawaii.mjml..."
assert_file_exists "$TEMPLATE_FILE" "Arquivo hackawaii.mjml existe no repositório"
assert_file_not_exists "$TYPO_FILE" "Arquivo com erro tipográfico hackawii.mjml não existe"
assert_regex "$TEMPLATE_FILE" '\{\{[[:space:]]*content_html[[:space:]]*\}\}' "Ponto de injeção content_html presente no template"
assert_regex_not "$TEMPLATE_FILE" '\{\{[[:space:]]*content[[:space:]]*\}\}' "Placeholder incorreto {{content}} ausente no template"

echo "==> [TEST] Verificando configuração do Papéli (papeli.toml)..."
assert_regex "$PAPELI_TOML" '^[[:space:]]*template_strategy[[:space:]]*=[[:space:]]*"static"' "template_strategy é static no default"
assert_regex "$PAPELI_TOML" '^[[:space:]]*template_html[[:space:]]*=[[:space:]]*"hackawaii\.mjml"' "template_html é hackawaii.mjml"
assert_regex "$PAPELI_TOML" '^[[:space:]]*template_pool[[:space:]]*=[[:space:]]*\["hackawaii\.mjml"\]' "template_pool contém apenas hackawaii.mjml"

echo "=============================================================================="
if [ "$ERRORS" -gt 0 ]; then
    echo "  [FALHA] Test suite concluída com $ERRORS erro(s)."
    exit 1
else
    echo "  [SUCESSO] Todas as verificações do template hackawaii foram aprovadas!"
    exit 0
fi
