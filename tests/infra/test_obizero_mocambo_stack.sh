#!/usr/bin/env bash
# ==============================================================================
# TESTE: Stack Mocambo e Roteamento Caddy no Obizero
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MOCAMBO_DIR="$REPO_ROOT/obizero/stacks/mocambo"
MOCAMBO_COMPOSE="$MOCAMBO_DIR/compose.yml"
MOCAMBO_ENV_EXAMPLE="$MOCAMBO_DIR/.env.example"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes da stack Mocambo e roteamento Caddy..."

# 1. Validar existência do compose.yml do Mocambo
if [[ ! -f "$MOCAMBO_COMPOSE" ]]; then
    echo "FALHA: Arquivo $MOCAMBO_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml do Mocambo encontrado."

    # 2. Validar serviço mocambo
    if ! grep -qE "^\s*mocambo:" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Serviço 'mocambo:' não declarado no compose."
        FAILED=1
    fi

    # 3. Validar volumes e redes
    if ! grep -q "/srv/mocambo/storage" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Volume de storage ausente no compose."
        FAILED=1
    fi

    if ! grep -q "infra_net" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Rede infra_net ausente no compose do Mocambo."
        FAILED=1
    fi

    # 4. Validar variáveis de ambiente essenciais
    if ! grep -q "STORAGE_DIR" "$MOCAMBO_COMPOSE" || ! grep -q "DB_PATH" "$MOCAMBO_COMPOSE"; then
        echo "FALHA: Variáveis de ambiente essenciais ausentes no compose."
        FAILED=1
    fi
fi

# 5. Validar .env.example
if [[ ! -f "$MOCAMBO_ENV_EXAMPLE" ]]; then
    echo "FALHA: Arquivo $MOCAMBO_ENV_EXAMPLE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo .env.example do Mocambo encontrado."
fi

# 6. Validar bloco no Caddyfile
if ! grep -q "vault.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco vault.{\$DOMAIN:lohn.in} não encontrado no Caddyfile."
    FAILED=1
fi

if ! grep -q "import vpn_only" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Restrição import vpn_only ausente no Caddyfile."
    FAILED=1
fi

if ! grep -q "/s/\*" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Rota pública de compartilhamento /s/* ausente no Caddyfile."
    FAILED=1
fi

if ! grep -q "reverse_proxy mocambo:8080" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Proxy reverso para mocambo:8080 ausente no Caddyfile."
    FAILED=1
fi

if [[ $FAILED -eq 0 ]]; then
    echo "=============================================================================="
    echo "RESULTADO: Todos os testes da stack Mocambo passaram com sucesso (GREEN)."
    exit 0
else
    echo "=============================================================================="
    echo "RESULTADO: Falhas detectadas nos testes da stack Mocambo."
    exit 1
fi
