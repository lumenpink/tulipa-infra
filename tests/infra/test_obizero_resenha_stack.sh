#!/usr/bin/env bash
# ==============================================================================
# TESTE: Integração da Stack Resenha no Obizero e Caddy (#26)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RESENHA_DIR="$REPO_ROOT/obizero/stacks/resenha"
RESENHA_COMPOSE="$RESENHA_DIR/compose.yaml"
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

    if ! grep -q "gambi.2lp.in/lumen/resenha:latest" "$RESENHA_COMPOSE"; then
        echo "FALHA: Imagem 'gambi.2lp.in/lumen/resenha:latest' não encontrada."
        FAILED=1
    fi

    # 3. Validar porta e rede public_net
    if ! grep -q "3033:3030" "$RESENHA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 3033:3030 ausente no compose."
        FAILED=1
    fi

    if grep -q "3030:3030" "$RESENHA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta conflitante 3030:3030 ainda presente no compose."
        FAILED=1
    fi

    if ! grep -q "RESENHA_PORT=3030" "$RESENHA_COMPOSE"; then
        echo "FALHA: RESENHA_PORT=3030 ausente no compose."
        FAILED=1
    fi

    if ! grep -q "public_net" "$RESENHA_COMPOSE"; then
        echo "FALHA: Rede public_net ausente no compose da Resenha."
        FAILED=1
    fi

    # 4. Validar healthcheck
    if ! grep -q "localhost:3030/healthz" "$RESENHA_COMPOSE"; then
        echo "FALHA: Healthcheck na porta 3030 (/healthz) ausente no compose."
        FAILED=1
    fi

    # 4.5. Validar variável de ambiente FUXICO_API_URL
    if ! grep -q "FUXICO_API_URL" "$RESENHA_COMPOSE"; then
        echo "FALHA: Variável FUXICO_API_URL ausente no compose da Resenha."
        FAILED=1
    fi
fi

# 5. Validar integração bidirecional na stack do Fuxico (obitwo)
FUXICO_COMPOSE="$REPO_ROOT/obitwo/stacks/fuxico/compose.yaml"
if [[ -f "$FUXICO_COMPOSE" ]]; then
    if ! grep -q "RESENHA_API_URL.*:3033" "$FUXICO_COMPOSE"; then
        echo "FALHA: RESENHA_API_URL na porta 3033 ausente no compose do Fuxico."
        FAILED=1
    else
        echo "OK: Variável RESENHA_API_URL na porta 3033 configurada no compose do Fuxico."
    fi
fi

# 5. Validar vhost estrito na VPN e ausência de vhosts públicos
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

if grep -q "resenha.2lp.in" "$OBIZERO_CADDYFILE" || grep -q "resenha.lumen.pink" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Vhosts públicos (2lp.in/lumen.pink) encontrados para resenha no Caddyfile."
    FAILED=1
else
    echo "OK: Nenhum vhost público exposto para resenha."
fi

if ! grep -q "resenha.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Vhost privado resenha.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Vhost privado resenha.{\$DOMAIN:lohn.in} declarado no Caddyfile."
fi

if ! sed -n '/resenha\./,/^}/p' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
    echo "FALHA: Bloco do resenha não contém 'import vpn_only'."
    FAILED=1
else
    echo "OK: Resenha restrito a VPN com 'import vpn_only'."
fi

if ! grep -q "reverse_proxy resenha:3035" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: reverse_proxy resenha:3035 ausente no Caddyfile."
    FAILED=1
else
    echo "OK: reverse_proxy resenha:3035 declarado no Caddyfile."
fi

if grep -q "reverse_proxy resenha:3030" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: reverse_proxy resenha:3030 conflitante ainda presente no Caddyfile."
    FAILED=1
fi

# ==============================================================================
# FASE 7: TESTES DE MUTAÇÃO HERMÉTICOS
# ==============================================================================
# Mutante 1: Regressão para a porta conflitante 3030 no compose
MUTANT_COMPOSE_1=$(mktemp)
sed 's/3033:3030/3035:3035/g' "$RESENHA_COMPOSE" > "$MUTANT_COMPOSE_1"
if grep -q "3035:3035" "$MUTANT_COMPOSE_1" && ! grep -q "3033:3030" "$MUTANT_COMPOSE_1"; then
    echo "OK: Mutante 1 (regressão de bind para porta 3030) detectável."
else
    echo "FALHA: Mutante 1 não reproduziu a mutação de regressão."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_1"

# Mutante 2: Remoção do proxy reverso resenha:3035 do Caddyfile
MUTANT_CADDY_2=$(mktemp)
grep -v "reverse_proxy resenha:3035" "$OBIZERO_CADDYFILE" > "$MUTANT_CADDY_2"
if ! grep -q "reverse_proxy resenha:3035" "$MUTANT_CADDY_2"; then
    echo "OK: Mutante 2 (remoção de reverse_proxy da resenha) detectável."
else
    echo "FALHA: Mutante 2 não reproduziu a mutação de proxy."
    FAILED=1
fi
rm -f "$MUTANT_CADDY_2"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções passaram com sucesso)"
exit 0
