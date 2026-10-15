#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Validação dos Limites de E-mail (100MB) no Cluster Baquara
# Ticket: #6
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

echo "==> [TEST] Verificando limites de 100MB no Postfix (obizero)..."
POSTFIX_OBIZERO="$REPO_ROOT/obizero/stacks/mail/static/dms/config/postfix-main.cf"
if [ ! -f "$POSTFIX_OBIZERO" ]; then
    echo "FALHA: $POSTFIX_OBIZERO não encontrado."
    ERRORS=$((ERRORS + 1))
else
    if grep -Eq '^[[:space:]]*message_size_limit[[:space:]]*=[[:space:]]*104857600' "$POSTFIX_OBIZERO"; then
        echo "  [OK] message_size_limit = 104857600 configurado no obizero"
    else
        echo "  [ERRO] message_size_limit = 104857600 ausente ou incorreto em $POSTFIX_OBIZERO"
        ERRORS=$((ERRORS + 1))
    fi

    if grep -Eq '^[[:space:]]*mailbox_size_limit[[:space:]]*=[[:space:]]*0' "$POSTFIX_OBIZERO"; then
        echo "  [OK] mailbox_size_limit = 0 configurado no obizero"
    else
        echo "  [ERRO] mailbox_size_limit = 0 ausente ou incorreto em $POSTFIX_OBIZERO"
        ERRORS=$((ERRORS + 1))
    fi
fi

echo "==> [TEST] Verificando limites no Dovecot (obizero)..."
DOVECOT_OBIZERO="$REPO_ROOT/obizero/stacks/mail/static/dms/config/dovecot.cf"
if [ ! -f "$DOVECOT_OBIZERO" ]; then
    echo "FALHA: $DOVECOT_OBIZERO não encontrado."
    ERRORS=$((ERRORS + 1))
else
    if grep -Eq 'quota_max_mail_size[[:space:]]*=[[:space:]]*100M' "$DOVECOT_OBIZERO"; then
        echo "  [OK] quota_max_mail_size = 100M configurado no Dovecot"
    else
        echo "  [ERRO] quota_max_mail_size = 100M ausente em $DOVECOT_OBIZERO"
        ERRORS=$((ERRORS + 1))
    fi
fi

echo "==> [TEST] Verificando limites no Postfix Relay (obione)..."
RELAY_OBIONE="$REPO_ROOT/obione/stacks/mail-relay/static/main.cf.template"
if [ ! -f "$RELAY_OBIONE" ]; then
    echo "FALHA: $RELAY_OBIONE não encontrado."
    ERRORS=$((ERRORS + 1))
else
    if grep -Eq '^[[:space:]]*message_size_limit[[:space:]]*=[[:space:]]*104857600' "$RELAY_OBIONE"; then
        echo "  [OK] message_size_limit = 104857600 configurado no obione relay"
    else
        echo "  [ERRO] message_size_limit = 104857600 ausente ou incorreto em $RELAY_OBIONE"
        ERRORS=$((ERRORS + 1))
    fi
fi

echo "=============================================================================="
if [ "$ERRORS" -gt 0 ]; then
    echo "RESULTADO: $ERRORS erro(s) encontrado(s). Teste FALHOU (RED)."
    exit 1
else
    echo "RESULTADO: Todos os testes passaram com sucesso (GREEN)."
    exit 0
fi
