#!/usr/bin/env bash
# ==============================================================================
# TESTE: Remoção do Serviço Dockge do Nó de Borda Obione (#9)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE_FILE="$REPO_ROOT/obione/stacks/infra/compose.yml"
CADDYFILE="$REPO_ROOT/obione/stacks/infra/static/caddy/Caddyfile"
DNSMASQ_FILE="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"

FAILED=0

echo "==> Executando testes de remoção do Dockge no obione..."

# 1. Validar que o compose.yml de infraestrutura do obione existe
if [[ ! -f "$COMPOSE_FILE" ]]; then
    echo "ERRO: Arquivo $COMPOSE_FILE não encontrado."
    exit 1
fi

# 2. Validar que o serviço dockge foi removido do compose.yml
if grep -qE "^\s*dockge:" "$COMPOSE_FILE"; then
    echo "FALHA: O serviço 'dockge:' ainda está declarado em $COMPOSE_FILE."
    FAILED=1
else
    echo "OK: Serviço 'dockge' ausente de compose.yml."
fi

if grep -q "louislam/dockge" "$COMPOSE_FILE"; then
    echo "FALHA: A imagem 'louislam/dockge' ainda está referenciada em $COMPOSE_FILE."
    FAILED=1
else
    echo "OK: Imagem 'louislam/dockge' ausente de compose.yml."
fi

# Mutante: porta 5001 não pode constar em nenhum lugar do compose nem do Caddyfile
if grep -q "5001" "$COMPOSE_FILE"; then
    echo "FALHA: Porta 5001 ainda referenciada em $COMPOSE_FILE."
    FAILED=1
else
    echo "OK: Porta 5001 ausente de compose.yml."
fi

# 3. Validar que caddy_edge permanece íntegro e sintaxe compose é válida
if ! grep -qE "^\s*caddy_edge:" "$COMPOSE_FILE"; then
    echo "FALHA: Serviço 'caddy_edge' não encontrado em $COMPOSE_FILE."
    FAILED=1
else
    echo "OK: Serviço 'caddy_edge' preservado em compose.yml."
fi

if ! grep -q '80:80' "$COMPOSE_FILE" || ! grep -q '443:443' "$COMPOSE_FILE"; then
    echo "FALHA: Portas 80/443 não configuradas para caddy_edge em $COMPOSE_FILE."
    FAILED=1
else
    echo "OK: Portas 80 e 443 configuradas em caddy_edge."
fi

if command -v docker >/dev/null 2>&1; then
    if docker compose -f "$COMPOSE_FILE" config >/dev/null 2>&1; then
        echo "OK: Sintaxe do compose.yml validada com 'docker compose config'."
    else
        echo "FALHA: docker compose config falhou ao validar $COMPOSE_FILE."
        FAILED=1
    fi
fi

# 4. Validar que a rota do dockge foi removida do Caddyfile e sintaxe do Caddyfile é válida
if [[ -f "$CADDYFILE" ]]; then
    if grep -q "reverse_proxy dockge:5001" "$CADDYFILE" || grep -qE "dockge\.\{\$DOMAIN" "$CADDYFILE"; then
        echo "FALHA: Rota reverse_proxy do dockge ainda está presente em $CADDYFILE."
        FAILED=1
    else
        echo "OK: Rota do dockge ausente do Caddyfile."
    fi

    if grep -q "5001" "$CADDYFILE"; then
        echo "FALHA: Porta 5001 ainda referenciada no Caddyfile."
        FAILED=1
    fi

    if command -v docker >/dev/null 2>&1; then
        if docker run --rm -v "$CADDYFILE:/etc/caddy/Caddyfile" caddy:alpine caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
            echo "OK: Sintaxe do Caddyfile validada com sucesso via 'caddy validate'."
        else
            echo "FALHA: caddy validate falhou para $CADDYFILE."
            FAILED=1
        fi
    fi
else
    echo "ERRO: Caddyfile não encontrado em $CADDYFILE."
    FAILED=1
fi

# 5. Validar que dockge.lohn.in foi removido do split-horizon no dnsmasq.conf
if [[ -f "$DNSMASQ_FILE" ]]; then
    if grep -q "dockge\.lohn\.in" "$DNSMASQ_FILE"; then
        echo "FALHA: Registro host-record para dockge.lohn.in ainda está presente em $DNSMASQ_FILE."
        FAILED=1
    else
        echo "OK: Registro dockge.lohn.in ausente do dnsmasq.conf do obione."
    fi
else
    echo "ERRO: Arquivo dnsmasq.conf não encontrado em $DNSMASQ_FILE."
    FAILED=1
fi

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as verificações e validações de mutação passaram com sucesso)"
exit 0
