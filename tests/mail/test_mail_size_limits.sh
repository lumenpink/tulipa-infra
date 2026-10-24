#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Validação dos Limites de E-mail (100MB) no Cluster Baquara
# Ticket: #6
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

POSTFIX_OBIZERO="$REPO_ROOT/obizero/stacks/mail/static/dms/config/postfix-main.cf"
DOVECOT_OBIZERO="$REPO_ROOT/obizero/stacks/mail/static/dms/config/dovecot.cf"
RELAY_OBIONE="$REPO_ROOT/obione/stacks/mail-relay/static/main.cf.template"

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

echo "==> [TEST] Verificando limites de 100MB no Postfix (obizero)..."
assert_regex "$POSTFIX_OBIZERO" '^[[:space:]]*message_size_limit[[:space:]]*=[[:space:]]*104857600([[:space:]]|$)' "message_size_limit estritamente 104857600 no obizero"
assert_regex "$POSTFIX_OBIZERO" '^[[:space:]]*mailbox_size_limit[[:space:]]*=[[:space:]]*0([[:space:]]|$)' "mailbox_size_limit estritamente 0 no obizero"

echo "==> [TEST] Verificando limites no Dovecot (obizero)..."
if grep -Eq '^[[:space:]]*quota_mail_size[[:space:]]*=[[:space:]]*100M([[:space:]]|$)' "$DOVECOT_OBIZERO" || awk '/plugin[[:space:]]*\{/,/\}/' "$DOVECOT_OBIZERO" | grep -Eq '^[[:space:]]*quota_max_mail_size[[:space:]]*=[[:space:]]*100M([[:space:]]|$)'; then
    echo "  [OK] quota_mail_size = 100M configurado no Dovecot (compatível com 2.4)"
else
    echo "  [ERRO] diretiva de cota de 100M ausente no Dovecot em $DOVECOT_OBIZERO"
    ERRORS=$((ERRORS + 1))
fi

echo "==> [TEST] Verificando limites no Postfix Relay (obione)..."
assert_regex "$RELAY_OBIONE" '^[[:space:]]*message_size_limit[[:space:]]*=[[:space:]]*104857600([[:space:]]|$)' "message_size_limit estritamente 104857600 no obione relay"
assert_regex "$RELAY_OBIONE" '^[[:space:]]*mailbox_size_limit[[:space:]]*=[[:space:]]*0([[:space:]]|$)' "mailbox_size_limit estritamente 0 no obione relay"

echo "=============================================================================="
if [ "$ERRORS" -gt 0 ]; then
    echo "RESULTADO: $ERRORS erro(s) encontrado(s). Teste FALHOU (RED)."
    exit 1
else
    echo "RESULTADO: Todos os testes passaram com sucesso (GREEN)."
    exit 0
fi
