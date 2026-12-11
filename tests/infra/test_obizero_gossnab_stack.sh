#!/usr/bin/env bash
# ==============================================================================
# TESTE: Stack Gossnab Daemon (gossnabd) no Obizero e Rota Caddy (#87)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GOSSNAB_DIR="$REPO_ROOT/obizero/stacks/gossnab"
GOSSNAB_COMPOSE="$GOSSNAB_DIR/compose.yaml"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes da stack Gossnab Daemon (gossnabd)..."

# 1. Validar existência do compose.yaml do Gossnab
if [[ ! -f "$GOSSNAB_COMPOSE" ]]; then
    echo "FALHA: Arquivo $GOSSNAB_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yaml do Gossnab encontrado."

    # 2. Validar serviço e imagem
    if ! grep -qE "^\s*gossnabd:" "$GOSSNAB_COMPOSE"; then
        echo "FALHA: Serviço 'gossnabd:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "gambi.2lp.in/lumen/gossnab:latest" "$GOSSNAB_COMPOSE"; then
        echo "FALHA: Imagem 'gambi.2lp.in/lumen/gossnab:latest' não encontrada."
        FAILED=1
    fi

    # 3. Validar rede public_net externa e MagicDNS Tailscale
    if ! grep -q "public_net" "$GOSSNAB_COMPOSE"; then
        echo "FALHA: Rede public_net ausente no compose do Gossnab."
        FAILED=1
    fi

    if ! grep -q "100.100.100.100" "$GOSSNAB_COMPOSE"; then
        echo "FALHA: DNS Tailscale (100.100.100.100) ausente no compose do Gossnab."
        FAILED=1
    fi

    if ! grep -q "ide-gondola.ts.net" "$GOSSNAB_COMPOSE"; then
        echo "FALHA: dns_search ide-gondola.ts.net ausente no compose do Gossnab."
        FAILED=1
    fi

    # 4. Validar healthcheck
    if ! grep -q "/healthz" "$GOSSNAB_COMPOSE"; then
        echo "FALHA: Healthcheck /healthz ausente no compose."
        FAILED=1
    fi

    # 4.1 Mutante: Validar persistência de dados
    if ! grep -q ":/data" "$GOSSNAB_COMPOSE"; then
        echo "FALHA: Mutante detectado - volume :/data ausente."
        FAILED=1
    fi

    # 4.2 Mutante: Assegurar que porta 8080 não é exposta diretamente no host (evita colisão com mocambo)
    if grep -qE "^\s*-\s*\"8080:8080\"" "$GOSSNAB_COMPOSE"; then
        echo "FALHA: Mutante detectado - porta 8080 não deve ser exposta no host; roteamento exclusivo via public_net e Caddy."
        FAILED=1
    fi
fi

# 5. Validar rota reversa no Caddyfile do Obizero
if ! grep -qE 'gossnab\.\{\$DOMAIN:lohn\.in\}' "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco 'gossnab.{\$DOMAIN:lohn.in}' ausente no Caddyfile."
    FAILED=1
fi

if ! grep -qE "reverse_proxy\s+gossnabd:8080" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Diretiva 'reverse_proxy gossnabd:8080' ausente no Caddyfile."
    FAILED=1
fi

if [[ $FAILED -eq 0 ]]; then
    echo "==> Todos os testes da stack Gossnab Daemon passaram com sucesso!"
    exit 0
else
    echo "==> Falha na validação da stack Gossnab Daemon."
    exit 1
fi
