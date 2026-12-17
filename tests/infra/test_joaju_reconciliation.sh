#!/usr/bin/env bash
# ==============================================================================
# TESTE: Reconciliação e Consolidação do Joaju no Obizero (#16 / #15)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

OBITWO_JOAJU_COMPOSE="$REPO_ROOT/obitwo/stacks/joaju/compose.yaml"
OBITWO_CADDYFILE="$REPO_ROOT/obitwo/stacks/infra/static/caddy/Caddyfile"
OBITWO_INFRA_COMPOSE="$REPO_ROOT/obitwo/stacks/infra/compose.yaml"

OBIZERO_JOAJU_DIR="$REPO_ROOT/obizero/stacks/joaju"
OBIZERO_JOAJU_COMPOSE="$OBIZERO_JOAJU_DIR/compose.yaml"
OBIZERO_JOAJU_GITIGNORE="$OBIZERO_JOAJU_DIR/.gitignore"
OBIZERO_JOAJU_ENV_EXAMPLE="$OBIZERO_JOAJU_DIR/.env.example"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

OBIONE_DNSMASQ="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"

FAILED=0

echo "==> Executando testes de reconciliação do Joaju entre obitwo e obizero..."

# ------------------------------------------------------------------------------
# 1. Descomissionamento no obitwo
# ------------------------------------------------------------------------------
if [[ -f "$OBITWO_JOAJU_COMPOSE" ]]; then
    echo "FALHA: Arquivo $OBITWO_JOAJU_COMPOSE ainda existe (deve ser removido no obitwo)."
    FAILED=1
else
    echo "OK: Stack do Joaju removida do obitwo."
fi

if grep -q "joaju:3000" "$OBITWO_CADDYFILE"; then
    echo "FALHA: Rota joaju:3000 ainda presente no Caddyfile do obitwo."
    FAILED=1
else
    echo "OK: Rota do Joaju removida do Caddyfile do obitwo."
fi

if grep -q "JOAJU_DOMAIN" "$OBITWO_INFRA_COMPOSE"; then
    echo "FALHA: Variável JOAJU_DOMAIN ainda presente no infra/compose.yml do obitwo."
    FAILED=1
else
    echo "OK: Variável JOAJU_DOMAIN limpa do compose infra do obitwo."
fi

OBITWO_FUXICO_COMPOSE="$REPO_ROOT/obitwo/stacks/fuxico/compose.yaml"
if ! grep -q "FUXICO_JOAJU_URL=.*100\.69\.210\.39:3000" "$OBITWO_FUXICO_COMPOSE"; then
    echo "FALHA: FUXICO_JOAJU_URL não aponta para a instância do obizero (100.69.210.39:3000)."
    FAILED=1
else
    echo "OK: Fuxico configurado para consumir instância interna do Joaju no obizero."
fi

# ------------------------------------------------------------------------------
# 2. Modularização e Versionamento no obizero
# ------------------------------------------------------------------------------
if [[ ! -f "$OBIZERO_JOAJU_COMPOSE" ]]; then
    echo "FALHA: Arquivo $OBIZERO_JOAJU_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml do Joaju encontrado no obizero."

    # Serviço essencial: joaju-web (daemon Axum puro)
    if ! grep -qE "^\s*joaju:" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Serviço 'joaju:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "lumenpink/joaju-web:latest" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Imagem 'lumenpink/joaju-web:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "joaju_net:" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Rede joaju_net ausente no compose do Joaju."
        FAILED=1
    fi

    if ! grep -q "\./data:/data" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Volume ./data:/data ausente no compose do Joaju."
        FAILED=1
    fi

    if command -v docker >/dev/null 2>&1; then
        if docker compose -f "$OBIZERO_JOAJU_COMPOSE" config >/dev/null 2>&1; then
            echo "OK: Sintaxe do compose.yml do Joaju validada com 'docker compose config'."
        else
            echo "FALHA: docker compose config falhou ao validar $OBIZERO_JOAJU_COMPOSE."
            FAILED=1
        fi
    fi
fi

# Arquivos de apoio
if [[ ! -f "$OBIZERO_JOAJU_GITIGNORE" ]]; then
    echo "FALHA: Arquivo $OBIZERO_JOAJU_GITIGNORE não encontrado."
    FAILED=1
else
    if ! grep -q "data/" "$OBIZERO_JOAJU_GITIGNORE"; then
        echo "FALHA: data/ não ignorado no .gitignore do Joaju."
        FAILED=1
    fi
fi

if [[ ! -f "$OBIZERO_JOAJU_ENV_EXAMPLE" ]]; then
    echo "FALHA: Arquivo $OBIZERO_JOAJU_ENV_EXAMPLE não encontrado."
    FAILED=1
fi

# ------------------------------------------------------------------------------
# 3. Sintaxe Caddy no obizero
# ------------------------------------------------------------------------------

if command -v docker >/dev/null 2>&1; then
    if cat "$OBIZERO_CADDYFILE" | docker run --rm -i -e CF_TOKEN=0000000000000000000000000000000000000000 gambi.2lp.in/lumen/caddy:custom-cloudflare caddy adapt --adapter caddyfile --config - >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile do obizero validada via 'caddy adapt'."
    else
        echo "FALHA: caddy adapt falhou para $OBIZERO_CADDYFILE."
        FAILED=1
    fi
fi

# ------------------------------------------------------------------------------
# 4. Resolução DNS no obione
# ------------------------------------------------------------------------------
if ! grep -qE "host-record=joaju\.lumen\.pink,100\.69\.210\.39,fd7a:115c:a1e0::b432:d227" "$OBIONE_DNSMASQ"; then
    echo "FALHA: joaju.lumen.pink não aponta para o IPv4 e IPv6 do obizero no dnsmasq.conf."
    FAILED=1
else
    echo "OK: joaju.lumen.pink aponta para o obizero (IPv4 e IPv6) no dnsmasq."
fi

if command -v docker >/dev/null 2>&1; then
    if cat "$OBIONE_DNSMASQ" | docker run --rm -i strm/dnsmasq:latest --test -C /dev/stdin 2>&1 | grep -q 'syntax check OK'; then
        echo "OK: Sintaxe do dnsmasq.conf validada com sucesso."
    else
        echo "FALHA: Sintaxe inválida no dnsmasq.conf."
        FAILED=1
    fi
fi

# ------------------------------------------------------------------------------
# Validação Final
# ------------------------------------------------------------------------------
if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções de reconciliação passaram com sucesso)"
exit 0
