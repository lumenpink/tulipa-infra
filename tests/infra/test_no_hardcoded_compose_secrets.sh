#!/usr/bin/env bash
# TESTE: Ausencia de defaults hardcoded de segredos/chaves em mail e lacraia (#129)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MAIL_COMPOSE="$REPO_ROOT/obizero/stacks/mail/compose.yaml"
MAIL_ENV_EX="$REPO_ROOT/obizero/stacks/mail/.env.example"
LACRAIA_COMPOSE="$REPO_ROOT/obizero/stacks/lacraia/compose.yaml"
LACRAIA_ENV_EX="$REPO_ROOT/obizero/stacks/lacraia/.env.example"

FAILED=0
check() {
    if eval "$2"; then
        echo "OK: $1"
    else
        echo "FALHA: $1"
        FAILED=1
    fi
}

check "mail/compose.yaml sem default em DOMAIN" "! grep -q '\${DOMAIN:-' '$MAIL_COMPOSE'"
check "mail/compose.yaml sem default em JWT_SECRET" "! grep -q '\${JWT_SECRET:-' '$MAIL_COMPOSE'"
check "mail/.env.example documenta JWT_SECRET" "grep -q '^JWT_SECRET=' '$MAIL_ENV_EX'"

check "lacraia/compose.yaml sem default em LACRAIA_MASTER_KEY" "! grep -q '\${LACRAIA_MASTER_KEY:-' '$LACRAIA_COMPOSE'"
check "lacraia/compose.yaml sem default em LASTFM_API_KEY" "! grep -q '\${LASTFM_API_KEY:-' '$LACRAIA_COMPOSE'"
check "lacraia/compose.yaml sem default em LASTFM_SHARED_SECRET" "! grep -q '\${LASTFM_SHARED_SECRET:-' '$LACRAIA_COMPOSE'"
check "lacraia/.env.example sem chaves/senhas reais" \
    "! grep -qE 'da2da4f74b847952244990b26ee6808c|fbe68aaafe4e830391a6c62ad4a914c6|LACRAIA_MASTER_KEY=2011' '$LACRAIA_ENV_EX'"

exit "$FAILED"
