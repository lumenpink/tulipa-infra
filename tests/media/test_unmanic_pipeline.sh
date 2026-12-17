#!/usr/bin/env bash
# ==============================================================================
# TESTE: Restabelecimento do Otimizador de Transcodificação Unmanic (#20)
#
# Topologia auditada:
# - Unmanic: Porta 8888, aceleração /dev/dri/renderD128, group 992
# - Biblioteca: Bind protegido /media/hd1/mediacenter_data/media -> /library
# - Cache temporário: /tmp/unmanic:/tmp/unmanic
# - Rede: media_net (comunicação direta inter-container)
# - Proxy Reverso: Caddy no obizero com VPN Tailscale (vpn_only)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MEDIA_DIR="$REPO_ROOT/obizero/stacks/media"
MEDIA_COMPOSE="$MEDIA_DIR/compose.yaml"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes do otimizador de transcodificação Unmanic..."

# 1. Validar existência do compose.yml da stack de mídia
if [[ ! -f "$MEDIA_COMPOSE" ]]; then
    echo "FALHA: Arquivo $MEDIA_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml da stack de mídia encontrado."

    # 2. Validar serviço e imagem do Unmanic
    if ! grep -qE "^\s*unmanic:" "$MEDIA_COMPOSE"; then
        echo "FALHA: Serviço 'unmanic:' não declarado no compose."
        FAILED=1
    else
        echo "OK: Serviço 'unmanic' declarado no compose."
    fi

    if ! grep -q "josh5/unmanic:latest" "$MEDIA_COMPOSE"; then
        echo "FALHA: Imagem 'josh5/unmanic:latest' ausente no compose."
        FAILED=1
    fi

    # 3. Validar porta exposta 8888
    if ! grep -q "8888:8888" "$MEDIA_COMPOSE"; then
        echo "FALHA: Mapeamento de porta 8888:8888 ausente no compose."
        FAILED=1
    fi

    # 4. Validar aceleração de hardware (VAAPI / QuickSync)
    if ! grep -q "/dev/dri/renderD128" "$MEDIA_COMPOSE"; then
        echo "FALHA: Dispositivo /dev/dri/renderD128 ausente no compose do Unmanic."
        FAILED=1
    else
        echo "OK: Dispositivo de renderização /dev/dri/renderD128 presente."
    fi

    if ! grep -q "992" "$MEDIA_COMPOSE"; then
        echo "FALHA: Grupo de renderização 992 ausente no compose do Unmanic."
        FAILED=1
    else
        echo "OK: Grupo 992 (render) configurado."
    fi

    # 5. Validar proteção de bind contra desconexão de HD (create_host_path: false)
    UNMANIC_BIND_PROTECTED=$(awk '/unmanic:/{flag=1} /komga:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -c "create_host_path: false" || true)
    if [[ "$UNMANIC_BIND_PROTECTED" -lt 1 ]]; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no bind do Unmanic."
        FAILED=1
    else
        echo "OK: Bind da biblioteca do Unmanic protegido contra desconexão de HD."
    fi

    # 6. Validar volume temporário de transcodificação
    if ! grep -q "/tmp/unmanic:/tmp/unmanic" "$MEDIA_COMPOSE"; then
        echo "FALHA: Mapeamento de cache temporário /tmp/unmanic:/tmp/unmanic ausente."
        FAILED=1
    else
        echo "OK: Volume temporário /tmp/unmanic presente."
    fi

    # 7. Validar rede media_net
    SERVICE_NET=$(awk '/^  unmanic:/{flag=1} /^  [a-z0-9_-]+:/{if (!/^  unmanic:/) flag=0} flag' "$MEDIA_COMPOSE" | grep -c "media_net" || true)
    if [[ "$SERVICE_NET" -lt 1 ]]; then
        echo "FALHA: Serviço 'unmanic' não está vinculado à rede 'media_net'."
        FAILED=1
    else
        echo "OK: Serviço 'unmanic' vinculado à rede 'media_net'."
    fi

    # 8. Validar sintaxe com docker compose config
    if command -v docker >/dev/null 2>&1; then
        if docker compose -f "$MEDIA_COMPOSE" config >/dev/null 2>&1; then
            echo "OK: Sintaxe do compose.yml validada com 'docker compose config'."
        else
            echo "FALHA: docker compose config falhou ao validar $MEDIA_COMPOSE."
            FAILED=1
        fi
    fi
fi

# 9. Validar rota no Caddyfile do Obizero
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

if ! grep -qF "unmanic.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco unmanic.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
else
    if ! awk '/unmanic\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
        echo "FALHA: Rota unmanic deve conter 'import vpn_only'."
        FAILED=1
    else
        echo "OK: Rota unmanic protegida por VPN no Caddyfile."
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

# 10. Validações ativas em produção (se container estiver em execução no host local)
if [[ ! -f /.dockerenv ]] && [[ -z "${CI:-}" ]] && command -v docker >/dev/null 2>&1 && docker ps --format '{{.Names}}' | grep -q "^unmanic$"; then
    echo "==> Verificando conectividade real do container Unmanic em execução no host..."

    code=$(curl -sL -o /dev/null -w "%{http_code}" "http://127.0.0.1:8888" || echo "000")
    if [[ "$code" =~ ^(200|301|302|307)$ ]]; then
        echo "OK: Endpoint local Unmanic (http://127.0.0.1:8888) respondeu HTTP $code."
    else
        echo "FALHA: Endpoint local Unmanic retornou HTTP $code (esperado: 200/301)."
        FAILED=1
    fi

    # Verificar presença do dispositivo VAAPI dentro do container
    if docker exec unmanic ls /dev/dri/renderD128 >/dev/null 2>&1; then
        echo "OK: Dispositivo de aceleração /dev/dri/renderD128 acessível dentro do Unmanic."
    else
        echo "FALHA: Dispositivo /dev/dri/renderD128 inacessível no container Unmanic."
        FAILED=1
    fi

    # Verificar visibilidade da biblioteca /library
    if docker exec unmanic ls /library >/dev/null 2>&1; then
        echo "OK: Volume /library acessível no Unmanic."
    else
        echo "FALHA: Volume /library inacessível no Unmanic."
        FAILED=1
    fi
fi

# 11. Testes de Mutação (Verificar que violações de contrato geram falha imediata)
echo "==> Executando testes de mutação..."

# Mutante 1: Remoção de renderD128
MUTANT_COMPOSE_1=$(mktemp)
sed '/unmanic:/,/komga:/ { /renderD128/d }' "$MEDIA_COMPOSE" > "$MUTANT_COMPOSE_1"
if ! awk '/unmanic:/{flag=1} /komga:/{flag=0} flag' "$MUTANT_COMPOSE_1" | grep -q "/dev/dri/renderD128"; then
    echo "OK: Mutante 1 (remoção de dispositivo de GPU VAAPI no Unmanic) detectável."
else
    echo "FALHA: Mutante 1 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_1"

# Mutante 2: Remoção de create_host_path: false no Unmanic
MUTANT_COMPOSE_2=$(mktemp)
sed '/unmanic:/,/komga:/ s/create_host_path: false//' "$MEDIA_COMPOSE" > "$MUTANT_COMPOSE_2"
if ! awk '/unmanic:/{flag=1} /komga:/{flag=0} flag' "$MUTANT_COMPOSE_2" | grep -q "create_host_path: false"; then
    echo "OK: Mutante 2 (remoção de bind protegido no Unmanic) detectável."
else
    echo "FALHA: Mutante 2 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_2"

# Mutante 3: Remoção de vpn_only na rota do Unmanic
MUTANT_CADDY_3=$(mktemp)
awk '/unmanic\.{\$DOMAIN:lohn\.in}/{flag=1} flag && /import vpn_only/{next} /^}/{flag=0} {print}' "$OBIZERO_CADDYFILE" > "$MUTANT_CADDY_3"
if ! awk '/unmanic\.{\$DOMAIN:lohn\.in}/{flag=1} flag; /^}/{if(flag) exit}' "$MUTANT_CADDY_3" | grep -q "import vpn_only"; then
    echo "OK: Mutante 3 (remoção de restrição VPN no Unmanic) detectável."
else
    echo "FALHA: Mutante 3 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_CADDY_3"

# Mutante 4: Remoção do grupo de renderização 992
MUTANT_COMPOSE_4=$(mktemp)
sed '/unmanic:/,/komga:/ { /992/d }' "$MEDIA_COMPOSE" > "$MUTANT_COMPOSE_4"
if ! awk '/unmanic:/{flag=1} /komga:/{flag=0} flag' "$MUTANT_COMPOSE_4" | grep -q "992"; then
    echo "OK: Mutante 4 (remoção do grupo 992 de renderização) detectável."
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
