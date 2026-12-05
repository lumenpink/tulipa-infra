#!/usr/bin/env bash
# ==============================================================================
# TESTE: Restabelecimento do Pipeline de Leitura e Mangá no Obizero (#19)
#
# Topologia auditada:
# - Komga: Porta 25600, bind /media/hd1/mediacenter_data/media/manga -> /data
# - Suwayomi: Porta 4567, bind /media/hd1/mediacenter_data/media/manga -> /manga
# - Flaresolverr integration: FLARESOLVERR_ENABLED=true e URL http://flaresolverr:8191
# - Rede: media_net (comunicação direta inter-container)
# - Proxy Reverso: Caddy no obizero com VPN Tailscale e Authelia SSO
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MEDIA_DIR="$REPO_ROOT/obizero/stacks/media"
MEDIA_COMPOSE="$MEDIA_DIR/compose.yaml"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes do pipeline de leitura e mangás (Komga e Suwayomi)..."

# 1. Validar existência do compose.yml da stack de mídia
if [[ ! -f "$MEDIA_COMPOSE" ]]; then
    echo "FALHA: Arquivo $MEDIA_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml da stack de mídia encontrado."

    # 2. Validar serviços e imagens de Komga e Suwayomi
    if ! grep -qE "^\s*komga:" "$MEDIA_COMPOSE"; then
        echo "FALHA: Serviço 'komga:' não declarado no compose."
        FAILED=1
    else
        echo "OK: Serviço 'komga' declarado no compose."
    fi

    if ! grep -qE "^\s*suwayomi:" "$MEDIA_COMPOSE"; then
        echo "FALHA: Serviço 'suwayomi:' não declarado no compose."
        FAILED=1
    else
        echo "OK: Serviço 'suwayomi' declarado no compose."
    fi

    if ! grep -q "gotson/komga:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'gotson/komga:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "ghcr.io/suwayomi/suwayomi-server:preview" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'ghcr.io/suwayomi/suwayomi-server:preview' ausente no compose."
        FAILED=1
    fi

    # 3. Validar portas expostas
    if ! grep -q "25600:25600" "$MEDIA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 25600:25600 ausente no compose."
        FAILED=1
    fi

    if ! grep -q "4567:4567" "$MEDIA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 4567:4567 ausente no compose."
        FAILED=1
    fi

    # 4. Validar integração Flaresolverr no Suwayomi
    if ! grep -q "FLARESOLVERR_ENABLED=true" "$MEDIA_COMPOSE" || ! grep -q "FLARESOLVERR_URL=http://flaresolverr:8191" "$MEDIA_COMPOSE"; then
        echo "FALHA: Variáveis de integração do Flaresolverr ausentes no Suwayomi."
        FAILED=1
    else
        echo "OK: Integração do Flaresolverr configurada no Suwayomi."
    fi

    # 5. Validar proteção de volumes contra desconexão de HD (create_host_path: false)
    KOMGA_BIND_PROTECTED=$(awk '/komga:/{flag=1} /suwayomi:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$KOMGA_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Komga."
        FAILED=1
    else
        echo "OK: Bind do Komga protegido contra desconexão de HD externo."
    fi

    SUWAYOMI_BIND_PROTECTED=$(awk '/suwayomi:/{flag=1} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$SUWAYOMI_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Suwayomi."
        FAILED=1
    else
        echo "OK: Bind do Suwayomi protegido contra desconexão de HD externo."
    fi

    # 6. Validar rede media_net vinculada aos serviços
    for s in "komga" "suwayomi"; do
        SERVICE_NET=$(awk "/^  ${s}:/{flag=1} /^  [a-z0-9_-]+:/{if (!/^  ${s}:/) flag=0} flag" "$MEDIA_COMPOSE" | grep -c "media_net" || true)
        if [[ "$SERVICE_NET" -lt 1 ]]; then
            echo "FALHA: Serviço '$s' não está vinculado à rede 'media_net'."
            FAILED=1
        fi
    done

    # 7. Validar sintaxe com docker compose config
    if command -v docker >/dev/null 2>&1; then
        if docker compose -f "$MEDIA_COMPOSE" config >/dev/null 2>&1; then
            echo "OK: Sintaxe do compose.yml validada com 'docker compose config'."
        else
            echo "FALHA: docker compose config falhou ao validar $MEDIA_COMPOSE."
            FAILED=1
        fi
    fi
fi

# 8. Validar rotas no Caddyfile do Obizero
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

if ! grep -qF "manga.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco manga.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
else
    if ! awk '/manga\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
        echo "FALHA: Rota manga deve conter 'import vpn_only'."
        FAILED=1
    fi
    if ! awk '/manga\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import authelia_auth"; then
        echo "FALHA: Rota manga deve conter 'import authelia_auth'."
        FAILED=1
    fi
    echo "OK: Rota manga configurada com VPN e Authelia SSO no Caddyfile."
fi

if ! grep -q "mangarr\.{\$DOMAIN:lohn\.in}.*suwayomi\.{\$DOMAIN:lohn\.in}" "$OBIZERO_CADDYFILE" && ! grep -qF "suwayomi.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Rota de mangarr/suwayomi ausente no Caddyfile."
    FAILED=1
else
    if ! awk '/suwayomi\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
        echo "FALHA: Rota mangarr/suwayomi deve conter 'import vpn_only'."
        FAILED=1
    fi
    if ! awk '/suwayomi\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import authelia_auth"; then
        echo "FALHA: Rota mangarr/suwayomi deve conter 'import authelia_auth'."
        FAILED=1
    fi
    echo "OK: Rota mangarr/suwayomi configurada com VPN e Authelia SSO no Caddyfile."
fi

# Validar Caddyfile sintaxe via caddy adapt se container disponível
if command -v docker >/dev/null 2>&1; then
    if cat "$OBIZERO_CADDYFILE" | docker run --rm -i -e CF_TOKEN=0000000000000000000000000000000000000000 caddy:custom-cloudflare caddy adapt --adapter caddyfile --config - >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile do obizero validada via 'caddy adapt'."
    else
        echo "FALHA: caddy adapt falhou para $OBIZERO_CADDYFILE."
        FAILED=1
    fi
fi

# 9. Validações ativas em produção (se containers estiverem em execução no host local)
if [[ ! -f /.dockerenv ]] && [[ -z "${CI:-}" ]] && command -v docker >/dev/null 2>&1 && docker ps --format '{{.Names}}' | grep -q "^komga$"; then
    echo "==> Verificando conectividade real dos containers em execução no host..."

    check_http() {
        local name="$1"
        local url="$2"
        local expected_pattern="$3"
        local code
        code=$(curl -s -o /dev/null -w "%{http_code}" "$url" || echo "000")
        if [[ "$code" =~ $expected_pattern ]]; then
            echo "OK: Endpoint local $name ($url) respondeu HTTP $code."
        else
            echo "FALHA: Endpoint local $name ($url) retornou HTTP $code (esperado: $expected_pattern)."
            FAILED=1
        fi
    }

    check_http "komga" "http://127.0.0.1:25600" "^(200|302|307)$"
    check_http "suwayomi" "http://127.0.0.1:4567" "^(200|302|307)$"

    # Verificar conectividade interna suwayomi -> flaresolverr:8191
    if docker exec suwayomi curl -s -o /dev/null -w "%{http_code}" http://flaresolverr:8191 | grep -qE "^(200|302|307)"; then
        echo "OK: Comunicação inter-container suwayomi -> flaresolverr:8191 funcional."
    else
        echo "FALHA: Comunicação inter-container suwayomi -> flaresolverr:8191 falhou."
        FAILED=1
    fi

    # Verificar visibilidade de volumes
    if docker exec komga ls /data >/dev/null 2>&1; then
        echo "OK: Volume /data acessível no Komga."
    else
        echo "FALHA: Volume /data inacessível no Komga."
        FAILED=1
    fi

    if docker exec suwayomi ls /manga >/dev/null 2>&1; then
        echo "OK: Volume /manga acessível no Suwayomi."
    else
        echo "FALHA: Volume /manga inacessível no Suwayomi."
        FAILED=1
    fi
fi

# 10. Testes de Mutação (Verificar que violações de contrato geram falha imediata)
echo "==> Executando testes de mutação..."

# Mutante 1: Ausência de create_host_path: false no Komga
MUTANT_COMPOSE_1=$(mktemp)
sed '/komga:/,/restart:/ s/create_host_path: false//' "$MEDIA_COMPOSE" > "$MUTANT_COMPOSE_1"
if ! awk '/komga:/{flag=1} /suwayomi:/{flag=0} flag' "$MUTANT_COMPOSE_1" | grep -q "create_host_path: false"; then
    echo "OK: Mutante 1 (remoção de bind protegido no Komga) detectável."
else
    echo "FALHA: Mutante 1 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_1"

# Mutante 2: Remoção de authelia_auth na rota do manga
MUTANT_CADDY_2=$(mktemp)
awk '/manga\.{\$DOMAIN:lohn\.in}/{flag=1} flag && /import authelia_auth/{next} /^}/{flag=0} {print}' "$OBIZERO_CADDYFILE" > "$MUTANT_CADDY_2"
if ! awk '/manga\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$MUTANT_CADDY_2" | grep -q "import authelia_auth"; then
    echo "OK: Mutante 2 (quebra de SSO/Authelia no Komga/Manga) detectável."
else
    echo "FALHA: Mutante 2 falhou ao reproduzir mutação."
    FAILED=1
fi
# Mutante 3: Ausência de create_host_path: false no Suwayomi
MUTANT_COMPOSE_3=$(mktemp)
sed '/suwayomi:/,$ s/create_host_path: false//' "$MEDIA_COMPOSE" > "$MUTANT_COMPOSE_3"
if ! awk '/suwayomi:/{flag=1} flag' "$MUTANT_COMPOSE_3" | grep -q "create_host_path: false"; then
    echo "OK: Mutante 3 (remoção de bind protegido no Suwayomi) detectável."
else
    echo "FALHA: Mutante 3 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_3"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções e testes de mutação passaram com sucesso)"
exit 0
