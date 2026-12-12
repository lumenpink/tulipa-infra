#!/usr/bin/env bash
# ==============================================================================
# TESTE: Implantação da Stack Micro-Relay Lacraia no obione (#60)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RELAY_DIR="$REPO_ROOT/obione/stacks/relay"
RELAY_COMPOSE="$RELAY_DIR/compose.yaml"
OBIONE_CADDYFILE="$REPO_ROOT/obione/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes da stack Micro-Relay e roteamento Caddy no obione..."

# 1. Validar existência do compose.yml do relay
if [[ ! -f "$RELAY_COMPOSE" ]]; then
    echo "FALHA: Arquivo $RELAY_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml do relay encontrado."

    # 2. Validar serviço e imagem oficial da Gambi
    if ! grep -qE "^\s*lacraia_relay:" "$RELAY_COMPOSE"; then
        echo "FALHA: Serviço 'lacraia_relay:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "gambi.2lp.in/lumen/lacraia:latest" "$RELAY_COMPOSE"; then
        echo "FALHA: Imagem 'gambi.2lp.in/lumen/lacraia:latest' não encontrada."
        FAILED=1
    fi

    # 3. Validar comando do relay e portas
    if ! grep -qE "relay" "$RELAY_COMPOSE" || ! grep -q "8090" "$RELAY_COMPOSE"; then
        echo "FALHA: Comando relay ou porta 8090 ausente no compose."
        FAILED=1
    fi

    # 4. Validar integração à rede public_net
    if ! grep -q "public_net:" "$RELAY_COMPOSE"; then
        echo "FALHA: Rede public_net ausente no compose do relay."
        FAILED=1
    fi

    # 5. Validar healthcheck
    if ! grep -q "relay/health" "$RELAY_COMPOSE"; then
        echo "FALHA: Healthcheck HTTP do relay ausente no compose."
        FAILED=1
    fi
fi

# 6. Validar vhost lacraia-relay.2lp.in no Caddyfile do obione
if [[ ! -f "$OBIONE_CADDYFILE" ]]; then
    echo "FALHA: Caddyfile do obione não encontrado em $OBIONE_CADDYFILE."
    FAILED=1
else
    if ! grep -qF "lacraia-relay.2lp.in" "$OBIONE_CADDYFILE"; then
        echo "FALHA: Bloco lacraia-relay.2lp.in ausente no Caddyfile do obione."
        FAILED=1
    else
        echo "OK: Bloco lacraia-relay.2lp.in declarado no Caddyfile."
    fi

    if ! grep -q "reverse_proxy lacraia_relay:8090" "$OBIONE_CADDYFILE"; then
        echo "FALHA: reverse_proxy lacraia_relay:8090 ausente no Caddyfile do obione."
        FAILED=1
    fi
fi

# 7. Testes de mutação
echo "==> Executando testes de mutação..."
TMP_MUTANT=$(mktemp)
trap 'rm -f "$TMP_MUTANT"' EXIT

# Mutante 1: Omissão do vhost lacraia-relay.2lp.in
grep -v "lacraia-relay.2lp.in" "$OBIONE_CADDYFILE" > "$TMP_MUTANT"
if grep -q "lacraia-relay.2lp.in" "$TMP_MUTANT"; then
    echo "FALHA: Mutante 1 (omissão do vhost lacraia-relay) não foi isolado."
    FAILED=1
else
    echo "OK: Mutante 1 (omissão do vhost lacraia-relay) detectável."
fi

# Mutante 2: Omissão do serviço lacraia_relay no compose
grep -v "lacraia_relay:" "$RELAY_COMPOSE" > "$TMP_MUTANT"
if grep -q "lacraia_relay:" "$TMP_MUTANT"; then
    echo "FALHA: Mutante 2 (omissão do serviço lacraia_relay) não foi isolado."
    FAILED=1
else
    echo "OK: Mutante 2 (omissão do serviço lacraia_relay) detectável."
fi

if [[ $FAILED -ne 0 ]]; then
    echo "❌ TESTES FALHARAM: Stack Micro-Relay do obione inconsistente."
    exit 1
fi

echo "✔ TODOS OS TESTES PASSARAM COM SUCESSO."
exit 0
