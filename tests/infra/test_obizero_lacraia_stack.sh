#!/usr/bin/env bash
# ==============================================================================
# TESTE: Modularização e Versionamento da Stack Lacraia (#14)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LACRAIA_DIR="$REPO_ROOT/obizero/stacks/lacraia"
LACRAIA_COMPOSE="$LACRAIA_DIR/compose.yaml"
if [[ ! -f "$LACRAIA_COMPOSE" && -f "$LACRAIA_DIR/compose.yml" ]]; then
    LACRAIA_COMPOSE="$LACRAIA_DIR/compose.yml"
fi
LACRAIA_GITIGNORE="$LACRAIA_DIR/.gitignore"
LACRAIA_ENV_EXAMPLE="$LACRAIA_DIR/.env.example"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes da stack Lacraia e roteamento Caddy..."

# 1. Validar existência do compose.yml da Lacraia
if [[ ! -f "$LACRAIA_COMPOSE" ]]; then
    echo "FALHA: Arquivo $LACRAIA_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml da Lacraia encontrado."

    # 2. Validar imagem e serviço
    if ! grep -qE "^\s*lacraia:" "$LACRAIA_COMPOSE"; then
        echo "FALHA: Serviço 'lacraia:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "gambi.2lp.in/lumen/lacraia:latest" "$LACRAIA_COMPOSE"; then
        echo "FALHA: Imagem 'gambi.2lp.in/lumen/lacraia:latest' não encontrada."
        FAILED=1
    fi

    # 3. Validar portas e volumes
    if ! grep -q "2011:2011" "$LACRAIA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 2011:2011 ausente no compose."
        FAILED=1
    fi

    if ! grep -q "\./data:/app/data" "$LACRAIA_COMPOSE" || ! grep -q "\./cache:/app/cache" "$LACRAIA_COMPOSE"; then
        echo "FALHA: Volumes ./data ou ./cache ausentes no compose da Lacraia."
        FAILED=1
    else
        echo "OK: Volumes de dados e cache declarados no compose."
    fi

    # 4. Validar integração à rede public_net e variáveis
    if ! grep -q "public_net:" "$LACRAIA_COMPOSE"; then
        echo "FALHA: Rede public_net ausente no compose da Lacraia."
        FAILED=1
    fi

    if ! grep -q "LACRAIA_DB_PATH" "$LACRAIA_COMPOSE" || ! grep -q "LASTFM_API_KEY" "$LACRAIA_COMPOSE"; then
        echo "FALHA: Variáveis de ambiente da Lacraia incompletas no compose."
        FAILED=1
    fi

    # Mutante: validar sintaxe via docker compose config
    if command -v docker >/dev/null 2>&1; then
        if docker compose -f "$LACRAIA_COMPOSE" config >/dev/null 2>&1; then
            echo "OK: Sintaxe do compose.yml da Lacraia validada com 'docker compose config'."
        else
            echo "FALHA: docker compose config falhou ao validar $LACRAIA_COMPOSE."
            FAILED=1
        fi
    fi
fi

# 5. Validar arquivos de apoio (.gitignore e .env.example)
if [[ ! -f "$LACRAIA_GITIGNORE" ]]; then
    echo "FALHA: Arquivo $LACRAIA_GITIGNORE não encontrado."
    FAILED=1
else
    if ! grep -q "data/" "$LACRAIA_GITIGNORE" || ! grep -q "cache/" "$LACRAIA_GITIGNORE"; then
        echo "FALHA: data/ ou cache/ não listados no .gitignore da Lacraia."
        FAILED=1
    else
        echo "OK: .gitignore configurado para proteger dados e cache."
    fi
fi

if [[ ! -f "$LACRAIA_ENV_EXAMPLE" ]]; then
    echo "FALHA: Arquivo $LACRAIA_ENV_EXAMPLE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo .env.example presente."
fi

# 6. Validar rota no Caddyfile do Obizero
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

if ! grep -qF "lacraia.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco lacraia.{\$DOMAIN:lohn.in} ausente no Caddyfile do obizero."
    FAILED=1
else
    echo "OK: Bloco lacraia.{\$DOMAIN:lohn.in} declarado no Caddyfile."
fi

if ! grep -q "reverse_proxy lacraia:2011" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: reverse_proxy lacraia:2011 ausente no Caddyfile."
    FAILED=1
fi

if awk '/lacraia/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
    echo "OK: Restrição 'import vpn_only' configurada para a rota da Lacraia."
else
    echo "FALHA: Rota da Lacraia deve conter 'import vpn_only'."
    FAILED=1
fi

if command -v docker >/dev/null 2>&1; then
    if cat "$OBIZERO_CADDYFILE" | docker run --rm -i -e CF_TOKEN=0000000000000000000000000000000000000000 gambi.2lp.in/lumen/caddy:custom-cloudflare caddy adapt --adapter caddyfile --config - >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile do obizero validada via 'caddy adapt'."
    else
        echo "FALHA: caddy adapt falhou para $OBIZERO_CADDYFILE."
        FAILED=1
    fi
fi

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções e validações de mutação passaram com sucesso)"
exit 0
