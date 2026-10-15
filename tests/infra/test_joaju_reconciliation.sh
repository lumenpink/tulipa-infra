#!/usr/bin/env bash
# ==============================================================================
# TESTE: Reconciliação e Consolidação do Joaju no Obizero (#16 / #15)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

OBITWO_JOAJU_COMPOSE="$REPO_ROOT/obitwo/stacks/joaju/compose.yml"
OBITWO_CADDYFILE="$REPO_ROOT/obitwo/stacks/infra/static/caddy/Caddyfile"
OBITWO_INFRA_COMPOSE="$REPO_ROOT/obitwo/stacks/infra/compose.yml"

OBIZERO_JOAJU_DIR="$REPO_ROOT/obizero/stacks/joaju"
OBIZERO_JOAJU_COMPOSE="$OBIZERO_JOAJU_DIR/compose.yml"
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

OBITWO_FUXICO_COMPOSE="$REPO_ROOT/obitwo/stacks/fuxico/compose.yml"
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

    # Serviços essenciais: joaju, kroki, kroki-mermaid
    if ! grep -qE "^\s*joaju:" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Serviço 'joaju:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "lumenpink/joaju:latest" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Imagem 'lumenpink/joaju:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -qE "^\s*kroki:" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Serviço 'kroki:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "yuzutech/kroki:0.32.1" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Imagem 'yuzutech/kroki:0.32.1' ausente no compose."
        FAILED=1
    fi

    if ! grep -qE "^\s*kroki-mermaid:" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Serviço 'kroki-mermaid:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "yuzutech/kroki-mermaid:0.32.1" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Imagem 'yuzutech/kroki-mermaid:0.32.1' ausente no compose."
        FAILED=1
    fi

    # Configuração de rede e dependências
    if ! grep -q "KROKI_MERMAID_HOST=kroki-mermaid" "$OBIZERO_JOAJU_COMPOSE" || ! grep -q "KROKI_MERMAID_PORT=8002" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: KROKI_MERMAID_HOST ou KROKI_MERMAID_PORT não configurado no kroki_gateway."
        FAILED=1
    fi

    if ! grep -q "KROKI_HOST=http://kroki_gateway:8000" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: KROKI_HOST não aponta para kroki_gateway no serviço joaju."
        FAILED=1
    fi

    if ! grep -q "depends_on:" "$OBIZERO_JOAJU_COMPOSE" || ! grep -q "kroki-mermaid" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Relação de dependência explícita (depends_on) ausente."
        FAILED=1
    fi

    if ! grep -q "public_net:" "$OBIZERO_JOAJU_COMPOSE" || ! grep -q "joaju_net:" "$OBIZERO_JOAJU_COMPOSE"; then
        echo "FALHA: Redes public_net ou joaju_net ausentes no compose do Joaju."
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
# 3. Roteamento Caddy no obizero
# ------------------------------------------------------------------------------
if ! grep -qF "joaju.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Rota joaju.{\$DOMAIN:lohn.in} ausente no Caddyfile do obizero."
    FAILED=1
else
    echo "OK: Rota joaju.{\$DOMAIN:lohn.in} declarada no Caddyfile do obizero."
fi

if ! grep -q "reverse_proxy joaju:3000" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: reverse_proxy joaju:3000 ausente no Caddyfile do obizero."
    FAILED=1
fi

if awk '/joaju/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
    echo "OK: Proteção 'import vpn_only' configurada para a rota do Joaju."
else
    echo "FALHA: Rota do Joaju deve conter 'import vpn_only'."
    FAILED=1
fi

if command -v docker >/dev/null 2>&1; then
    if docker run --rm -e CF_TOKEN=0000000000000000000000000000000000000000 -v "$OBIZERO_CADDYFILE:/etc/caddy/Caddyfile" caddy:custom-cloudflare caddy adapt --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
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
    if docker run --rm -v "$OBIONE_DNSMASQ:/etc/dnsmasq.conf:ro" strm/dnsmasq:latest --test 2>&1 | grep -q 'syntax check OK'; then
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
