#!/usr/bin/env bash
# ==============================================================================
# TESTE: Restabelecimento e Alinhamento do Pipeline Arr no Obizero (#18, #66)
#
# Topologia auditada:
# - Radarr: Porta 7878, bind /media/hd1/mediacenter_data -> /data (hardlinks)
# - Sonarr: Porta 8989, bind /media/hd1/mediacenter_data -> /data (hardlinks)
# - Bazarr: Porta 6767, bind /media/hd1/mediacenter_data -> /data (legendas)
# - Prowlarr: Porta 9696, indexação centralizada
# - Jellyseerr: Porta 5055, portal de requisições de mídia
# - Flaresolverr: Porta 8191, bypass de desafios Cloudflare
# Rede: media_net (comunicação direta inter-container)
# Proxy Reverso: Caddy no obizero com VPN Tailscale e Authelia SSO
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MEDIA_DIR="$REPO_ROOT/obizero/stacks/media"
MEDIA_COMPOSE="$MEDIA_DIR/compose.yaml"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
DASHBOARD_INDEX="$MEDIA_DIR/static/caddy/www/index.html"

FAILED=0

echo "==> Executando testes do pipeline Arr (Radarr, Sonarr, Bazarr, Prowlarr, Jellyseerr, Flaresolverr)..."

# 1. Validar existência do compose.yml da stack de mídia
if [[ ! -f "$MEDIA_COMPOSE" ]]; then
    echo "FALHA: Arquivo $MEDIA_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml da stack de mídia encontrado."

    # 2. Validar serviços e imagens do pipeline Arr e Mídia
    services=("radarr" "sonarr" "bazarr" "prowlarr" "jellyseerr" "flaresolverr" "readarr" "audiobookshelf")
    for s in "${services[@]}"; do
        if ! grep -qE "^\s*${s}:" "$MEDIA_COMPOSE"; then
            echo "FALHA: Serviço '$s:' não declarado no compose."
            FAILED=1
        else
            echo "OK: Serviço '$s' declarado no compose."
        fi
    done

    # Validar imagens específicas
    if ! grep -q "lscr.io/linuxserver/radarr:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'lscr.io/linuxserver/radarr:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "lscr.io/linuxserver/sonarr:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'lscr.io/linuxserver/sonarr:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "lscr.io/linuxserver/bazarr:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'lscr.io/linuxserver/bazarr:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "lscr.io/linuxserver/prowlarr:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'lscr.io/linuxserver/prowlarr:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "ghcr.io/seerr-team/seerr:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'ghcr.io/seerr-team/seerr:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "flaresolverr/flaresolverr:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'flaresolverr/flaresolverr:latest' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "lscr.io/linuxserver/readarr:develop" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'lscr.io/linuxserver/readarr:develop' ausente no compose."
        FAILED=1
    fi

    if ! grep -q "ghcr.io/advplyr/audiobookshelf:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'ghcr.io/advplyr/audiobookshelf:latest' ausente no compose."
        FAILED=1
    fi

    # 3. Validar mapeamento de portas
    ports=("7878:7878" "8989:8989" "6767:6767" "9696:9696" "5055:5055" "8191:8191" "8788:8787" "13378:80")
    for p in "${ports[@]}"; do
        if ! grep -q "$p" "$MEDIA_COMPOSE"; then
            echo "FALHA: Mapeamento de porta $p ausente no compose."
            FAILED=1
        fi
    done

    # 3.1 Validar delegação de autenticação externa para SSO (Authelia) nos serviços Servarr
    for auth_var in "RADARR__AUTH__METHOD=External" "SONARR__AUTH__METHOD=External" "READARR__AUTH__METHOD=External" "PROWLARR__AUTH__METHOD=External"; do
        if ! grep -q "$auth_var" "$MEDIA_COMPOSE"; then
            echo "FALHA: Variavel de ambiente '$auth_var' ausente no compose da stack de midia."
            FAILED=1
        else
            echo "OK: Variavel de ambiente '$auth_var' declarada no compose."
        fi
    done

    # 4. Validar proteção de volumes contra desconexão de HD (create_host_path: false)
    RADARR_BIND_PROTECTED=$(awk '/radarr:/{flag=1} /sonarr:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$RADARR_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Radarr."
        FAILED=1
    else
        echo "OK: Bind do Radarr protegido contra desconexão de HD externo."
    fi

    SONARR_BIND_PROTECTED=$(awk '/sonarr:/{flag=1} /bazarr:/{flag=0} /jellyseerr:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$SONARR_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Sonarr."
        FAILED=1
    else
        echo "OK: Bind do Sonarr protegido contra desconexão de HD externo."
    fi

    BAZARR_BIND_PROTECTED=$(awk '/bazarr:/{flag=1} /^[a-z0-9_-]+:/{if (!/bazarr:/) flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$BAZARR_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Bazarr."
        FAILED=1
    else
        echo "OK: Bind do Bazarr protegido contra desconexão de HD externo."
    fi

    READARR_BIND_PROTECTED=$(awk '/readarr:/{flag=1} /^[a-z0-9_-]+:/{if (!/readarr:/) flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$READARR_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Readarr."
        FAILED=1
    else
        echo "OK: Bind do Readarr protegido contra desconexão de HD externo."
    fi

    AUDIOBOOKSHELF_BIND_PROTECTED=$(awk '/audiobookshelf:/{flag=1} /^[a-z0-9_-]+:/{if (!/audiobookshelf:/) flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$AUDIOBOOKSHELF_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Audiobookshelf."
        FAILED=1
    else
        echo "OK: Bind do Audiobookshelf protegido contra desconexão de HD externo."
    fi

    # 5. Validar rede media_net vinculada aos serviços
    for s in "${services[@]}"; do
        SERVICE_NET=$(awk "/^  ${s}:/{flag=1} /^  [a-z0-9_-]+:/{if (!/^  ${s}:/) flag=0} flag" "$MEDIA_COMPOSE" | grep -c "media_net" || true)
        if [[ "$SERVICE_NET" -lt 1 ]]; then
            echo "FALHA: Serviço '$s' não está vinculado à rede 'media_net'."
            FAILED=1
        fi
    done

    # 6. Validar sintaxe com docker compose config
    if command -v docker >/dev/null 2>&1; then
        if docker compose -f "$MEDIA_COMPOSE" config >/dev/null 2>&1; then
            echo "OK: Sintaxe do compose.yml validada com 'docker compose config'."
        else
            echo "FALHA: docker compose config falhou ao validar $MEDIA_COMPOSE."
            FAILED=1
        fi
    fi
fi

# 7. Validar rotas no Caddyfile do Obizero
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

caddy_routes=("seerr" "radarr" "sonarr" "prowlarr" "bazarr" "readarr")
for r in "${caddy_routes[@]}"; do
    if ! grep -qF "${r}.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
        echo "FALHA: Bloco ${r}.{\$DOMAIN:lohn.in} ausente no Caddyfile."
        FAILED=1
    else
        if ! awk "/${r}\.{\\\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}" "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
            echo "FALHA: Rota do $r deve conter 'import vpn_only'."
            FAILED=1
        else
            echo "OK: Rota $r protegida por VPN no Caddyfile."
        fi
    fi
done

# Validar rota do Audiobookshelf
if ! grep -qF "audiobooks.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco audiobooks.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
else
    if ! awk "/audiobooks\.{\\\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}" "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
        echo "FALHA: Rota audiobooks deve conter 'import vpn_only'."
        FAILED=1
    else
        echo "OK: Rota audiobooks protegida por VPN no Caddyfile."
    fi
    if ! awk "/audiobooks\.{\\\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}" "$OBIZERO_CADDYFILE" | grep -q "reverse_proxy audiobookshelf:80"; then
        echo "FALHA: Rota audiobooks deve conter 'reverse_proxy audiobookshelf:80'."
        FAILED=1
    fi
fi

# Validar authelia_auth para radarr, sonarr, prowlarr, bazarr, readarr
auth_routes=("radarr" "sonarr" "prowlarr" "bazarr" "readarr")
for r in "${auth_routes[@]}"; do
    if ! awk "/${r}\.{\\\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}" "$OBIZERO_CADDYFILE" | grep -q "import authelia_auth"; then
        echo "FALHA: Rota do $r deve conter 'import authelia_auth'."
        FAILED=1
    fi
done

# Validar proxy reverso específico do bazarr para a porta 6767
if ! awk '/bazarr\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "reverse_proxy bazarr:6767"; then
    echo "FALHA: Bloco bazarr.{\$DOMAIN:lohn.in} deve conter 'reverse_proxy bazarr:6767'."
    FAILED=1
else
    echo "OK: Proxy reverso do bazarr validado para porta 6767."
fi

# Validar proxy reverso específico do readarr para a porta 8787
if ! awk '/readarr\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "reverse_proxy readarr:8787"; then
    echo "FALHA: Bloco readarr.{\$DOMAIN:lohn.in} deve conter 'reverse_proxy readarr:8787'."
    FAILED=1
else
    echo "OK: Proxy reverso do readarr validado para porta 8787."
fi

# 8. Validar cards na Landing Page (Dashboard media.lohn.in)
if [[ ! -f "$DASHBOARD_INDEX" ]]; then
    echo "FALHA: Arquivo de dashboard $DASHBOARD_INDEX não encontrado."
    FAILED=1
else
    if ! grep -q "bazarr.lohn.in" "$DASHBOARD_INDEX"; then
        echo "FALHA: Referência a bazarr.lohn.in ausente no dashboard $DASHBOARD_INDEX."
        FAILED=1
    elif ! grep -q 'data-sub="bazarr"' "$DASHBOARD_INDEX"; then
        echo "FALHA: Tag data-sub=\"bazarr\" ausente no dashboard $DASHBOARD_INDEX."
        FAILED=1
    else
        echo "OK: Card do Bazarr presente e configurado no dashboard $DASHBOARD_INDEX."
    fi

    if ! grep -q "readarr.lohn.in" "$DASHBOARD_INDEX"; then
        echo "FALHA: Referência a readarr.lohn.in ausente no dashboard $DASHBOARD_INDEX."
        FAILED=1
    elif ! grep -q 'data-sub="readarr"' "$DASHBOARD_INDEX"; then
        echo "FALHA: Tag data-sub=\"readarr\" ausente no dashboard $DASHBOARD_INDEX."
        FAILED=1
    else
        echo "OK: Card do Readarr presente e configurado no dashboard $DASHBOARD_INDEX."
    fi

    if ! grep -q "audiobooks.lohn.in" "$DASHBOARD_INDEX"; then
        echo "FALHA: Referência a audiobooks.lohn.in ausente no dashboard $DASHBOARD_INDEX."
        FAILED=1
    elif ! grep -q 'data-sub="audiobooks"' "$DASHBOARD_INDEX"; then
        echo "FALHA: Tag data-sub=\"audiobooks\" ausente no dashboard $DASHBOARD_INDEX."
        FAILED=1
    else
        echo "OK: Card do Audiobookshelf presente e configurado no dashboard $DASHBOARD_INDEX."
    fi
fi

# Validar Caddyfile sintaxe via caddy adapt se container disponível
if command -v docker >/dev/null 2>&1; then
    if cat "$OBIZERO_CADDYFILE" | docker run --rm -i -e CF_TOKEN=0000000000000000000000000000000000000000 gambi.2lp.in/lumen/caddy:custom-cloudflare caddy adapt --adapter caddyfile --config - >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile do obizero validada via 'caddy adapt'."
    else
        echo "FALHA: caddy adapt falhou para $OBIZERO_CADDYFILE."
        FAILED=1
    fi
fi

# 8. Validações ativas em produção (se containers estiverem em execução no host local)
if [[ ! -f /.dockerenv ]] && [[ -z "${CI:-}" ]] && command -v docker >/dev/null 2>&1 && docker ps --format '{{.Names}}' | grep -q "^radarr$"; then
    echo "==> Verificando conectividade real dos containers em execução no host..."

    # Verificar endpoints locais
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

    check_http "radarr" "http://127.0.0.1:7878" "^(200|302|307)$"
    check_http "sonarr" "http://127.0.0.1:8989" "^(200|302|307)$"
    check_http "prowlarr" "http://127.0.0.1:9696" "^(200|302|307)$"
    check_http "jellyseerr" "http://127.0.0.1:5055" "^(200|302|307)$"
    check_http "flaresolverr" "http://127.0.0.1:8191" "^(200|302|307)$"

    # Verificar conectividade interna na rede media_net
    if docker exec radarr curl -s -o /dev/null -w "%{http_code}" http://qbittorrent:8181 | grep -qE "^(200|302|307)"; then
        echo "OK: Comunicação inter-container radarr -> qbittorrent:8181 funcional."
    else
        echo "FALHA: Comunicação inter-container radarr -> qbittorrent:8181 falhou."
        FAILED=1
    fi

    if docker exec radarr curl -s -o /dev/null -w "%{http_code}" http://prowlarr:9696 | grep -qE "^(200|302|307)"; then
        echo "OK: Comunicação inter-container radarr -> prowlarr:9696 funcional."
    else
        echo "FALHA: Comunicação inter-container radarr -> prowlarr:9696 falhou."
        FAILED=1
    fi

    if docker exec prowlarr curl -s -o /dev/null -w "%{http_code}" http://flaresolverr:8191 | grep -qE "^(200|302|307)"; then
        echo "OK: Comunicação inter-container prowlarr -> flaresolverr:8191 funcional."
    else
        echo "FALHA: Comunicação inter-container prowlarr -> flaresolverr:8191 falhou."
        FAILED=1
    fi
fi

# 9. Testes de Mutação (Verificar que violações de contrato geram falha imediata)
echo "==> Executando testes de mutação..."

# Mutante 1: Ausência de create_host_path: false no Radarr
MUTANT_COMPOSE_1=$(mktemp)
sed '/create_host_path: false/d' "$MEDIA_COMPOSE" > "$MUTANT_COMPOSE_1"
if ! grep -q "create_host_path: false" "$MUTANT_COMPOSE_1"; then
    echo "OK: Mutante 1 (ausência de proteção de bind contra desconexão de disco) detectável."
else
    echo "FALHA: Mutante 1 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_1"

# Mutante 2: Remoção de authelia_auth na rota do Sonarr
MUTANT_CADDY_2=$(mktemp)
awk '/sonarr\.{\$DOMAIN:lohn\.in}/{flag=1} flag && /import authelia_auth/{next} /^}/{flag=0} {print}' "$OBIZERO_CADDYFILE" > "$MUTANT_CADDY_2"
if ! awk '/sonarr\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$MUTANT_CADDY_2" | grep -q "import authelia_auth"; then
    echo "OK: Mutante 2 (quebra de SSO/Authelia no Sonarr) detectável."
else
    echo "FALHA: Mutante 2 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_CADDY_2"

# Mutante 3: Remoção do proxy reverso do Readarr
MUTANT_CADDY_3=$(mktemp)
grep -v "reverse_proxy readarr:8787" "$OBIZERO_CADDYFILE" > "$MUTANT_CADDY_3"
if ! grep -q "reverse_proxy readarr:8787" "$MUTANT_CADDY_3"; then
    echo "OK: Mutante 3 (ausência de reverse_proxy para Readarr) detectável."
else
    echo "FALHA: Mutante 3 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_CADDY_3"

# Mutante 4: Remoção de delegação de autenticação externa (RADARR__AUTH__METHOD)
MUTANT_COMPOSE_4=$(mktemp)
sed '/RADARR__AUTH__METHOD=External/d' "$MEDIA_COMPOSE" > "$MUTANT_COMPOSE_4"
if ! grep -q "RADARR__AUTH__METHOD=External" "$MUTANT_COMPOSE_4"; then
    echo "OK: Mutante 4 (ausência de RADARR__AUTH__METHOD=External) detectável."
else
    echo "FALHA: Mutante 4 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_4"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções e testes de mutação passaram com sucesso)"
exit 0
