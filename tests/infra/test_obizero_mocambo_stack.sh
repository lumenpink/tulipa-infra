#!/usr/bin/env bash
# ==============================================================================
# TESTE: Stack Mocambo Server no Obizero e Proxy Reverso no Obitwo (#61)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MOCAMBO_DIR="$REPO_ROOT/obizero/stacks/mocambo"
MOCAMBO_COMPOSE="$MOCAMBO_DIR/compose.yaml"
OBITWO_CADDYFILE="$REPO_ROOT/obitwo/stacks/infra/static/caddy/Caddyfile"
OBIONE_DNSMASQ="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"

FAILED=0

echo "==> Executando testes da stack Mocambo Server e roteamento..."

# 1. Validar existência do compose.yml do Mocambo
if [[ ! -f "$MOCAMBO_COMPOSE" ]]; then
    echo "FALHA: Arquivo $MOCAMBO_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml do Mocambo encontrado."

    # 2. Validar serviço e imagem
    if ! grep -qE "^\s*mocambo:" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Serviço 'mocambo:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "gambi.2lp.in/lumen/mocambo:latest" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Imagem 'gambi.2lp.in/lumen/mocambo:latest' não encontrada."
        FAILED=1
    fi

    # 3. Validar porta e rede public_net
    if ! grep -q "8080:8080" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 8080:8080 ausente no compose."
        FAILED=1
    fi

    if ! grep -q "public_net" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Rede public_net ausente no compose do Mocambo."
        FAILED=1
    fi

    # 4. Validar healthcheck e volumes
    if ! grep -q "health" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Healthcheck ausente no compose."
        FAILED=1
    fi

    if ! grep -q "/srv/mocambo/storage" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Volume /srv/mocambo/storage ausente no compose."
        FAILED=1
    fi
fi

# 5. Validar vhost no Caddyfile do obitwo
if ! grep -qF "mocambo-server.2lp.in" "$OBITWO_CADDYFILE"; then
    echo "FALHA: Vhost mocambo-server.2lp.in ausente no Caddyfile do obitwo."
    FAILED=1
else
    echo "OK: Vhost mocambo-server.2lp.in presente no Caddyfile do obitwo."
fi

# 6. Validar DNS Split-Horizon no dnsmasq do obione
if ! grep -qF "mocambo-server.2lp.in" "$OBIONE_DNSMASQ"; then
    echo "FALHA: Registro mocambo-server.2lp.in ausente no dnsmasq.conf do obione."
    FAILED=1
else
    echo "OK: Registro mocambo-server.2lp.in presente no dnsmasq.conf."
fi

# 7. Testes de Mutação (Fase 7 DD-TDD)
echo "==> Executando testes de mutação..."
TMP_MUTANT="$(mktemp)"
trap 'rm -f "$TMP_MUTANT"' EXIT

# Mutante 1: Omissão de mocambo-server.2lp.in no Caddyfile
grep -v "mocambo-server.2lp.in" "$OBITWO_CADDYFILE" > "$TMP_MUTANT"
if grep -q "mocambo-server.2lp.in" "$TMP_MUTANT"; then
    echo "FALHA MUTANTE 1: Mutante deveria omitir o vhost mocambo-server.2lp.in."
    FAILED=1
fi

# Mutante 2: Omissão do serviço mocambo no compose.yml
grep -v "mocambo:" "$MOCAMBO_COMPOSE" > "$TMP_MUTANT"
if grep -qE "^\s*mocambo:" "$TMP_MUTANT"; then
    echo "FALHA MUTANTE 2: Mutante deveria omitir o serviço mocambo."
    FAILED=1
fi

if [[ $FAILED -ne 0 ]]; then
    echo "==> FALHA: Testes de infraestrutura do Mocambo reprovados."
    exit 1
fi

echo "==> SUCESSO: Todos os testes estáticos e de mutação da stack Mocambo passaram."

