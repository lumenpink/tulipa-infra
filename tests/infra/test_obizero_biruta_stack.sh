#!/usr/bin/env bash
# ==============================================================================
# TESTE: Integração da Stack Biruta no Obizero, Caddy e Authelia (#48)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BIRUTA_DIR="$REPO_ROOT/obizero/stacks/biruta"
BIRUTA_COMPOSE="$BIRUTA_DIR/compose.yaml"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
AUTHELIA_CONF="$REPO_ROOT/obizero/stacks/auth/static/authelia/configuration.yml"

FAILED=0

echo "==> Executando testes da stack Biruta, Caddy e Authelia..."

# 1. Validar existência do compose.yaml do Biruta
if [[ ! -f "$BIRUTA_COMPOSE" ]]; then
    echo "FALHA: Arquivo $BIRUTA_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yaml do Biruta encontrado."

    if ! grep -qE "^\s*biruta:" "$BIRUTA_COMPOSE"; then
        echo "FALHA: Serviço 'biruta:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "image: biruta:latest" "$BIRUTA_COMPOSE"; then
        echo "FALHA: Imagem 'biruta:latest' não encontrada."
        FAILED=1
    fi

    if ! grep -q "/home/lumen/telemetria:/vault:rw" "$BIRUTA_COMPOSE"; then
        echo "FALHA: Montagem do vault em /home/lumen/telemetria não configurada."
        FAILED=1
    fi

    if ! grep -q "public_net" "$BIRUTA_COMPOSE"; then
        echo "FALHA: Rede public_net ausente no compose do Biruta."
        FAILED=1
    fi

    if ! grep -q "manifest=1" "$BIRUTA_COMPOSE"; then
        echo "FALHA: Healthcheck no endpoint de manifesto ausente no compose."
        FAILED=1
    fi
fi

# 2. Validar vhost no Caddyfile
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

if ! grep -q "biruta.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Vhost biruta.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Vhost biruta.{\$DOMAIN:lohn.in} declarado no Caddyfile."
fi

if ! sed -n '/biruta\./,/^}/p' "$OBIZERO_CADDYFILE" | grep -q "import authelia_auth"; then
    echo "FALHA: Bloco do Biruta não contém 'import authelia_auth'."
    FAILED=1
else
    echo "OK: Biruta protegido por Authelia com 'import authelia_auth'."
fi

if ! grep -q "reverse_proxy biruta:8080" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: reverse_proxy biruta:8080 ausente no Caddyfile."
    FAILED=1
else
    echo "OK: reverse_proxy biruta:8080 declarado no Caddyfile."
fi

if command -v docker >/dev/null 2>&1; then
    if cat "$OBIZERO_CADDYFILE" | docker run --rm -i -e CF_TOKEN=0000000000000000000000000000000000000000 gambi.2lp.in/lumen/caddy:custom-cloudflare caddy adapt --adapter caddyfile --config - >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile do obizero validada via 'caddy adapt'."
    else
        echo "FALHA: caddy adapt falhou ao validar Caddyfile com Biruta."
        FAILED=1
    fi
fi

# 3. Validar regra no Authelia
if [[ ! -f "$AUTHELIA_CONF" ]]; then
    echo "ERRO: Arquivo $AUTHELIA_CONF não encontrado."
    exit 1
fi

if ! grep -q "biruta.lohn.in" "$AUTHELIA_CONF"; then
    echo "FALHA: Domínio biruta.lohn.in ausente no configuration.yml do Authelia."
    FAILED=1
else
    echo "OK: Domínio biruta.lohn.in configurado no Authelia."
fi

if ! sed -n '/biruta\.lohn\.in/,/policy:/p' "$AUTHELIA_CONF" | grep -q "user:lumen"; then
    echo "FALHA: Regra do Authelia para biruta.lohn.in não restringe a user:lumen."
    FAILED=1
else
    echo "OK: Regra de acesso do Biruta restrita com sucesso à usuária lumen."
fi

if ! grep -q "remember_me: '90d'" "$AUTHELIA_CONF"; then
    echo "FALHA: Sessão de 90 dias ausente na configuração do Authelia."
    FAILED=1
else
    echo "OK: Sessão longa (90 dias) configurada no Authelia."
fi

# 4. Testes de Mutação (Fase 7 GOST)
echo "==> Executando testes de mutação para a stack Biruta..."

# Mutante 1: Omissão de authelia_auth no Caddy
MUTANT_CADDY=$(mktemp)
sed '/biruta\./,/^}/s/import authelia_auth//' "$OBIZERO_CADDYFILE" > "$MUTANT_CADDY"
if ! sed -n '/biruta\./,/^}/p' "$MUTANT_CADDY" | grep -q "import authelia_auth"; then
    echo "OK: Mutante 1 (remoção de Authelia SSO no Caddy) detectável."
else
    echo "FALHA: Mutante 1 não reproduziu mutação."
    FAILED=1
fi
rm -f "$MUTANT_CADDY"

# Mutante 2: Alteração de política de usuário no Authelia
MUTANT_AUTHELIA=$(mktemp)
sed 's/user:lumen/user:invasor/' "$AUTHELIA_CONF" > "$MUTANT_AUTHELIA"
if ! sed -n '/biruta\.lohn\.in/,/policy:/p' "$MUTANT_AUTHELIA" | grep -q "user:lumen"; then
    echo "OK: Mutante 2 (quebra de restrição user:lumen no Authelia) detectável."
else
    echo "FALHA: Mutante 2 não reproduziu mutação."
    FAILED=1
fi
rm -f "$MUTANT_AUTHELIA"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções e mutações passaram com sucesso)"
exit 0
