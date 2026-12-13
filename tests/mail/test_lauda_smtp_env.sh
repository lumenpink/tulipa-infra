#!/usr/bin/env bash
# TESTE: Variaveis SMTP autenticadas do lauda-server no mail/compose.yaml (#127)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE="$REPO_ROOT/obizero/stacks/mail/compose.yaml"
ENV_EX="$REPO_ROOT/obizero/stacks/mail/.env.example"

FAILED=0
check() {
    if eval "$2"; then
        echo "OK: $1"
    else
        echo "FALHA: $1"
        FAILED=1
    fi
}

check "LAUDA_SMTP_HOST=mailserver" "grep -q 'LAUDA_SMTP_HOST=mailserver' '$COMPOSE'"
check "LAUDA_SMTP_PORT=587" "grep -q 'LAUDA_SMTP_PORT=587' '$COMPOSE'"
check "LAUDA_SMTP_USERNAME sem default" "grep -q 'LAUDA_SMTP_USERNAME=\${LAUDA_SMTP_USERNAME}' '$COMPOSE'"
check "LAUDA_SMTP_PASSWORD sem default" "grep -q 'LAUDA_SMTP_PASSWORD=\${LAUDA_SMTP_PASSWORD}' '$COMPOSE'"
check "LAUDA_SMTP_TLS_SERVER_NAME=mail.lohn.in" "grep -q 'LAUDA_SMTP_TLS_SERVER_NAME=mail.lohn.in' '$COMPOSE'"
check ".env.example documenta LAUDA_SMTP_USERNAME e LAUDA_SMTP_PASSWORD" \
    "grep -q '^LAUDA_SMTP_USERNAME=' '$ENV_EX' && grep -q '^LAUDA_SMTP_PASSWORD=' '$ENV_EX'"

exit "$FAILED"
