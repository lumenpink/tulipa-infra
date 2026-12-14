#!/usr/bin/env bash
# TESTE: Stack Trama no obitwo e vhost trama.2lp.in (#130)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE="$REPO_ROOT/obitwo/stacks/trama/compose.yaml"
ENV_EX="$REPO_ROOT/obitwo/stacks/trama/.env.example"
CADDYFILE="$REPO_ROOT/obitwo/stacks/infra/static/caddy/Caddyfile"
OBITWO_CONF="$REPO_ROOT/shared/blau-ops/hosts/obitwo.conf"

FAILED=0
check() {
    if eval "$2"; then
        echo "OK: $1"
    else
        echo "FALHA: $1"
        FAILED=1
    fi
}

check "compose.yaml do trama existe" "test -f '$COMPOSE'"
check "compose.yaml usa data/ e cache/" "grep -q './data:/data' '$COMPOSE' && grep -q './cache:/cache' '$COMPOSE'"
check "compose.yaml sem segredos/tokens hardcoded" "! grep -qiE 'PASSWORD|SECRET|TOKEN' '$COMPOSE'"
check "compose.yaml declara healthcheck" "grep -q 'healthcheck:' '$COMPOSE'"
check ".env.example documenta TRAMA_DB e TRAMA_SECRETS_DIR" "grep -q '^TRAMA_DB=' '$ENV_EX' && grep -q '^TRAMA_SECRETS_DIR=' '$ENV_EX'"
check "Caddyfile declara trama.2lp.in -> trama:3000" "grep -q '^trama.2lp.in {' '$CADDYFILE' && grep -q 'reverse_proxy trama:3000' '$CADDYFILE'"
check "obitwo.conf inclui trama na allowlist" "grep -q 'trama' '$OBITWO_CONF'"

docker compose -f "$COMPOSE" config -q
echo "OK: sintaxe do compose.yaml do trama validada."

exit "$FAILED"
