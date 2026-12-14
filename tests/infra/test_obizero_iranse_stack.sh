#!/usr/bin/env bash
# TESTE: Stack Iransé no obizero e nome DNS iranse.lohn.in (#137)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE="$REPO_ROOT/obizero/stacks/iranse/compose.yaml"
CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
DNSMASQ="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"
OBIZERO_CONF="$REPO_ROOT/shared/blau-ops/hosts/obizero.conf"

FAILED=0
check() {
    if eval "$2"; then
        echo "OK: $1"
    else
        echo "FALHA: $1"
        FAILED=1
    fi
}

check "compose.yaml do iranse existe" "test -f '$COMPOSE'"
check "compose.yaml aponta para ollama:11434 e usa internal_net" \
    "grep -q 'IRANSE_OLLAMA_URL=http://ollama:11434' '$COMPOSE' && grep -q 'internal_net' '$COMPOSE'"
check "compose.yaml declara healthcheck" "grep -q 'healthcheck:' '$COMPOSE'"
check "Caddyfile declara iranse.{\$DOMAIN:lohn.in} com vpn_only" \
    "grep -q 'iranse\.{\$DOMAIN:lohn.in}' '$CADDYFILE' && grep -A3 'iranse\.{\$DOMAIN:lohn.in}' '$CADDYFILE' | grep -q 'import vpn_only'"
check "dnsmasq wildcard .lohn.in aponta para obizero (100.69.210.39)" \
    "grep -q '^address=/\.lohn\.in/100\.69\.210\.39' '$DNSMASQ'"
check "obizero.conf inclui iranse" "grep -q 'iranse' '$OBIZERO_CONF'"

docker compose -f "$COMPOSE" config -q
echo "OK: sintaxe do compose.yaml do iranse validada."

exit "$FAILED"
