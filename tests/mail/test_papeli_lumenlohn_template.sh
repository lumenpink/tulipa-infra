#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Validação do Domínio lumenlohn.com.br e Template Pericial no Papéli
# Ticket: #56
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

PAPELI_TOML="$REPO_ROOT/obizero/stacks/mail/static/papeli/papeli.toml"
TEMPLATE_FILE="$REPO_ROOT/obizero/stacks/mail/static/papeli/templates/lumenlohn.mjml"
POSTFIX_VIRTUAL="$REPO_ROOT/obizero/stacks/mail/static/dms/config/postfix-virtual.cf"
RELAY_ENV_EXAMPLE="$REPO_ROOT/obione/stacks/mail-relay/.env.example"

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

assert_regex_not_pcre() {
    local file="$1"
    local pattern="$2"
    local desc="$3"

    if [ ! -f "$file" ]; then
        echo "  [ERRO] Arquivo não encontrado: $file"
        ERRORS=$((ERRORS + 1))
        return
    fi

    if grep -Pq "$pattern" "$file" 2>/dev/null; then
        echo "  [ERRO] $desc (padrão indesejado '$pattern' encontrado em $file)"
        ERRORS=$((ERRORS + 1))
    else
        echo "  [OK] $desc"
    fi
}

echo "==> [TEST] Verificando existência e integridade do template lumenlohn.mjml..."
assert_file_exists "$TEMPLATE_FILE" "Arquivo lumenlohn.mjml existe no repositório"
assert_regex "$TEMPLATE_FILE" '\{\{[[:space:]]*content_html[[:space:]]*\}\}' "Ponto de injeção content_html presente no template"
assert_regex_not "$TEMPLATE_FILE" '<mj-image|<img' "Template é 100% autocontido sem tags de imagens externas"
assert_regex_not_pcre "$TEMPLATE_FILE" '[\x{1F300}-\x{1FAD6}\x{1F900}-\x{1F9FF}\x{2600}-\x{26FF}\x{2700}-\x{27BF}]' "Zero emojis no template para compatibilidade corporativa"
assert_regex "$TEMPLATE_FILE" 'PERÍCIA[[:space:]]*•[[:space:]]*COMPLIANCE[[:space:]]*•[[:space:]]*CONTRATOS DE TI[[:space:]]*•[[:space:]]*MEDIAÇÃO' "Cabeçalho com metadados periciais qualificado como Contratos de TI presente"
assert_regex "$TEMPLATE_FILE" 'Assistência Técnica Judicial (&|&amp;) Auditoria Pericial de TI' "Subtítulo do cabeçalho blindado e sem quebras presente"
assert_regex "$TEMPLATE_FILE" 'Bacharela em Direito' "Designação correta de gênero Bacharela em Direito presente"
assert_regex "$TEMPLATE_FILE" 'prefers-color-scheme:[[:space:]]*dark' "Suporte a modo escuro presente no template"

echo "==> [TEST] Verificando integridade da assinatura e rodapé pericial..."
assert_regex "$TEMPLATE_FILE" 'pericia@lumenlohn\.com\.br' "E-mail de contato pericia@lumenlohn.com.br presente na assinatura"
assert_regex "$TEMPLATE_FILE" '\(48\)[[:space:]]*99812-0812' "Telefone de contato institucional presente na assinatura"
assert_regex "$TEMPLATE_FILE" 'Grande Florianópolis/SC e atuação remota em todo o território nacional' "Jurisdição territorial distribuída na linha dedicada"
assert_regex "$TEMPLATE_FILE" 'sigilo profissional' "Aviso de sigilo profissional presente no rodapé"
assert_regex_not_pcre "$TEMPLATE_FILE" '(?s)footer-card.*?Lumen Müller Lohn Freitas' "Nome da titular ausente do rodapé para evitar redundância"

echo "==> [TEST] Verificando configuração do Papéli (papeli.toml)..."
assert_regex "$PAPELI_TOML" '\[domains\."lumenlohn\.com\.br"\]' "Seção do domínio lumenlohn.com.br declarada no papeli.toml"
assert_regex "$PAPELI_TOML" 'template_html[[:space:]]*=[[:space:]]*"lumenlohn\.mjml"' "template_html do domínio configurado para lumenlohn.mjml"
assert_regex "$PAPELI_TOML" 'template_strategy[[:space:]]*=[[:space:]]*"static"' "template_strategy é estático para envio consistente"

echo "==> [TEST] Verificando configuração do Postfix Virtual (obizero)..."
assert_regex "$POSTFIX_VIRTUAL" '^@lumenlohn\.com\.br[[:space:]]+hi@lumen\.pink$' "Catch-all de lumenlohn.com.br encaminhando para hi@lumen.pink"

echo "==> [TEST] Verificando configuração do Relay (obione)..."
assert_regex "$RELAY_ENV_EXAMPLE" 'lumenlohn\.com\.br' "Domínio lumenlohn.com.br contemplado no exemplo do relay do obione"

echo "=============================================================================="
if [ "$ERRORS" -gt 0 ]; then
    echo "  [FALHA] Test suite concluída com $ERRORS erro(s). (RED esperado)"
    exit 1
else
    echo "  [SUCESSO] Todas as verificações do domínio lumenlohn.com.br foram aprovadas!"
    exit 0
fi
