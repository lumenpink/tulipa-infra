#!/usr/bin/env bash
# TESTE: Stack Trama no obitwo em modo condominio e vhosts trama/blau (#130, #145)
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

validate_env_example() {
    local txt="$1"
    echo "$txt" | grep -q '^TRAMA_TENANTS_DIR=/data/tenants$' || return 1
    ! echo "$txt" | grep -qE '^(TRAMA_DB|TRAMA_SECRETS_DIR|TRAMA_MEDIA_DIR|TRAMA_PASSWORD)=' || return 1
    return 0
}

check "compose.yaml do trama existe" "test -f '$COMPOSE'"
check "compose.yaml usa data/ e cache/" "grep -q './data:/data' '$COMPOSE' && grep -q './cache:/cache' '$COMPOSE'"
check "compose.yaml sem segredos/tokens hardcoded" "! grep -qiE 'PASSWORD|SECRET|TOKEN' '$COMPOSE'"
check "compose.yaml declara healthcheck" "grep -q 'healthcheck:' '$COMPOSE'"
check ".env.example documenta TRAMA_TENANTS_DIR=/data/tenants sem variaveis single-tenant ou senha" \
    "validate_env_example \"\$(cat '$ENV_EX')\""
check "Caddyfile declara trama.2lp.in -> trama:3000" "grep -q '^trama.2lp.in {' '$CADDYFILE' && grep -q 'reverse_proxy trama:3000' '$CADDYFILE'"
check "Caddyfile declara blau.2lp.in -> trama:3000" "grep -q '^blau.2lp.in {' '$CADDYFILE'"
check "obitwo.conf inclui trama na allowlist" "grep -q 'trama' '$OBITWO_CONF'"

docker compose -f "$COMPOSE" config -q
echo "OK: sintaxe do compose.yaml do trama validada."

# Testes de mutacao (Fase 7 DD-TDD)
MUT1="$(printf 'APP_UID=1001\nTRAMA_DB=/data/trama.db\nTRAMA_TENANTS_DIR=/data/tenants\n')"
if validate_env_example "$MUT1"; then
    echo "FALHA MUTANTE 1: coexistencia ambigua TRAMA_DB + TRAMA_TENANTS_DIR nao foi detectada."
    FAILED=1
else
    echo "OK: Mutante 1 (TRAMA_DB + TRAMA_TENANTS_DIR) detectado."
fi

MUT2="$(printf 'APP_UID=1001\nTRAMA_TENANTS_DIR=/data/tenants\nTRAMA_PASSWORD=segredo\n')"
if validate_env_example "$MUT2"; then
    echo "FALHA MUTANTE 2: TRAMA_PASSWORD em .env.example nao foi detectada."
    FAILED=1
else
    echo "OK: Mutante 2 (TRAMA_PASSWORD) detectado."
fi

exit "$FAILED"
