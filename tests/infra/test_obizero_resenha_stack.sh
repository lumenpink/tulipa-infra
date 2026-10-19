#!/usr/bin/env bash
# ==============================================================================
# TESTE: Integração da Stack Resenha no Obizero e Caddy (#26)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RESENHA_DIR="$REPO_ROOT/obizero/stacks/resenha"
RESENHA_COMPOSE="$RESENHA_DIR/compose.yml"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes da stack Resenha e roteamento Caddy..."

# 1. Validar existência do compose.yml da Resenha
if [[ ! -f "$RESENHA_COMPOSE" ]]; then
    echo "FALHA: Arquivo $RESENHA_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml da Resenha encontrado."

    # 2. Validar serviço e imagem
    if ! grep -qE "^\s*resenha:" "$RESENHA_COMPOSE"; then
        echo "FALHA: Serviço 'resenha:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "lumenpink/resenha:latest" "$RESENHA_COMPOSE"; then
        echo "FALHA: Imagem 'lumenpink/resenha:latest' não encontrada."
        FAILED=1
    fi

    # 3. Validar porta e rede public_net
    if ! grep -q "3030:3030" "$RESENHA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 3030:3030 ausente no compose."
        FAILED=1
    fi

    if ! grep -q "public_net" "$RESENHA_COMPOSE"; then
        echo "FALHA: Rede public_net ausente no compose da Resenha."
        FAILED=1
    fi

    # 4. Validar healthcheck
    if ! grep -q "healthz" "$RESENHA_COMPOSE"; then
        echo "FALHA: Healthcheck na rota /healthz ausente no compose."
        FAILED=1
    fi
fi

# 5. Validar vhost e roteamento no Caddyfile do Obizero
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

if ! grep -q "resenha.2lp.in" "$OBIZERO_CADDYFILE" || ! grep -q "resenha.lumen.pink" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Vhost resenha.2lp.in / resenha.lumen.pink ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Vhost resenha declarado no Caddyfile."
fi

if ! grep -q "reverse_proxy resenha:3030" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: reverse_proxy resenha:3030 ausente no Caddyfile."
    FAILED=1
else
    echo "OK: reverse_proxy resenha:3030 declarado no Caddyfile."
fi

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções passaram com sucesso)"
exit 0
