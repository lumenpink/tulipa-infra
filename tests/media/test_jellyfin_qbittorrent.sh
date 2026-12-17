#!/usr/bin/env bash
# ==============================================================================
# TESTE: Auditoria e Restabelecimento do Jellyfin e qBittorrent (#17)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MEDIA_DIR="$REPO_ROOT/obizero/stacks/media"
MEDIA_COMPOSE="$MEDIA_DIR/compose.yaml"
MEDIA_GITIGNORE="$MEDIA_DIR/.gitignore"
MEDIA_ENV_EXAMPLE="$MEDIA_DIR/.env.example"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes da stack de mídia (Jellyfin e qBittorrent)..."

# 1. Validar existência do compose.yml da stack de mídia
if [[ ! -f "$MEDIA_COMPOSE" ]]; then
    echo "FALHA: Arquivo $MEDIA_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml da stack de mídia encontrado."

    # 2. Validar serviço e imagem do Jellyfin
    if ! grep -qE "^\s*jellyfin:" "$MEDIA_COMPOSE"; then
        echo "FALHA: Serviço 'jellyfin:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "lscr.io/linuxserver/jellyfin:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'lscr.io/linuxserver/jellyfin:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "8096:8096" "$MEDIA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 8096:8096 ausente para o Jellyfin."
        FAILED=1
    fi

    if ! grep -q "/dev/dri/renderD128" "$MEDIA_COMPOSE"; then
        echo "FALHA: Aceleração de hardware (/dev/dri/renderD128) ausente no Jellyfin."
        FAILED=1
    fi

    # 3. Validar serviço e imagem do qBittorrent
    if ! grep -qE "^\s*qbittorrent:" "$MEDIA_COMPOSE"; then
        echo "FALHA: Serviço 'qbittorrent:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "lscr.io/linuxserver/qbittorrent:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'lscr.io/linuxserver/qbittorrent:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "8181:8181" "$MEDIA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 8181:8181 ausente para o qBittorrent."
        FAILED=1
    fi

    # 4. Validar resiliência a desconexão de HD externo (create_host_path: false)
    JELLYFIN_BIND_PROTECTED=$(awk '/jellyfin:/{flag=1} /qbittorrent:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$JELLYFIN_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Jellyfin."
        FAILED=1
    else
        echo "OK: Bind do Jellyfin protegido contra desconexão de HD."
    fi

    if ! grep -q "992" "$MEDIA_COMPOSE"; then
        echo "FALHA: Grupo de renderização 992 ausente no Jellyfin."
        FAILED=1
    fi

    if ! grep -q "WEBUI_PORT=8181" "$MEDIA_COMPOSE"; then
        echo "FALHA: Variável WEBUI_PORT=8181 ausente no qBittorrent."
        FAILED=1
    fi

    if ! grep -qE "^\s*media_net:" "$MEDIA_COMPOSE"; then
        echo "FALHA: Rede media_net não declarada no compose."
        FAILED=1
    fi

    QBIT_BIND_PROTECTED=$(awk '/qbittorrent:/{flag=1} /prowlarr:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$QBIT_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do qBittorrent."
        FAILED=1
    else
        echo "OK: Bind do qBittorrent protegido contra desconexão de HD."
    fi

    UNMANIC_BIND_PROTECTED=$(awk '/unmanic:/{flag=1} /komga:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$UNMANIC_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Unmanic."
        FAILED=1
    else
        echo "OK: Bind do Unmanic protegido contra desconexão de HD."
    fi

    # Mutante: validar sintaxe via docker compose config
    if command -v docker >/dev/null 2>&1; then
        if docker compose -f "$MEDIA_COMPOSE" config >/dev/null 2>&1; then
            echo "OK: Sintaxe do compose.yml da stack de mídia validada com 'docker compose config'."
        else
            echo "FALHA: docker compose config falhou ao validar $MEDIA_COMPOSE."
            FAILED=1
        fi
    fi
fi

# 5. Validar arquivos de apoio (.gitignore e .env.example)
if [[ ! -f "$MEDIA_GITIGNORE" ]]; then
    echo "FALHA: Arquivo $MEDIA_GITIGNORE não encontrado."
    FAILED=1
else
    if ! grep -q "config/" "$MEDIA_GITIGNORE" || ! grep -q "\.env" "$MEDIA_GITIGNORE"; then
        echo "FALHA: config/ ou .env não listados no .gitignore da stack de mídia."
        FAILED=1
    else
        echo "OK: .gitignore configurado para proteger pastas de configuração."
    fi
fi

if [[ ! -f "$MEDIA_ENV_EXAMPLE" ]]; then
    echo "FALHA: Arquivo $MEDIA_ENV_EXAMPLE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo .env.example da stack de mídia presente."
fi

# 6. Validar rotas no Caddyfile do Obizero
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

if ! grep -qF "jellyfin.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco jellyfin.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
else
    if ! awk '/jellyfin/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
        echo "FALHA: Rota do Jellyfin deve conter 'import vpn_only'."
        FAILED=1
    else
        echo "OK: Rota do Jellyfin protegida por VPN declarada no Caddyfile."
    fi
fi

if ! grep -qF "torrents.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco torrents.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
else
    if ! awk '/torrents/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import authelia_auth"; then
        echo "FALHA: Rota de torrents deve conter autenticação 'import authelia_auth'."
        FAILED=1
    else
        echo "OK: Rota de torrents protegida por Authelia SSO declarada no Caddyfile."
    fi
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

echo "==> STATUS: GREEN (Todas as asserções da stack de mídia passaram com sucesso)"
exit 0
