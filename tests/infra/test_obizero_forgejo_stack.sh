#!/usr/bin/env bash
# ==============================================================================
# TESTE: Modularização e Borda do Forgejo Git Server (#13)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FORGEJO_COMPOSE="$REPO_ROOT/obizero/stacks/forgejo/compose.yml"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
OBIONE_CADDYFILE="$REPO_ROOT/obione/stacks/infra/static/caddy/Caddyfile"
DNSMASQ_CONF="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"

FAILED=0

echo "==> Executando testes da stack do Forgejo e roteamento de borda..."

# 1. Validar existência do compose.yml do Forgejo
if [[ ! -f "$FORGEJO_COMPOSE" ]]; then
    echo "FALHA: Arquivo $FORGEJO_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml do Forgejo encontrado."

    # 2. Validar imagem e serviço
    if ! grep -qE "^\s*forgejo:" "$FORGEJO_COMPOSE"; then
        echo "FALHA: Serviço 'forgejo:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "code.forgejo.org/forgejo/forgejo:10.0.1" "$FORGEJO_COMPOSE"; then
        echo "FALHA: Imagem oficial 'code.forgejo.org/forgejo/forgejo:10.0.1' não encontrada."
        FAILED=1
    fi

    # 3. Validar resiliência com create_host_path: false para ambos os mounts em /media/hd2
    HD_MOUNTS_COUNT=$(grep -c "create_host_path:\s*false" "$FORGEJO_COMPOSE" || true)
    if [[ "$HD_MOUNTS_COUNT" -lt 2 ]]; then
        echo "FALHA: Esperado ao menos 2 diretivas 'create_host_path: false' para os mounts de hd2, encontrado $HD_MOUNTS_COUNT."
        FAILED=1
    else
        echo "OK: Diretiva 'create_host_path: false' presente para proteção de desconexão de HD ($HD_MOUNTS_COUNT mounts protegidos)."
    fi

    # 4. Validar portas e redes
    if ! grep -q "3030:3000" "$FORGEJO_COMPOSE" || ! grep -q "2222:22" "$FORGEJO_COMPOSE"; then
        echo "FALHA: Mapeamento de portas 3030:3000 ou 2222:22 ausente no compose."
        FAILED=1
    fi

    if ! grep -q "internal_net:" "$FORGEJO_COMPOSE" || ! grep -q "public_net:" "$FORGEJO_COMPOSE"; then
        echo "FALHA: Redes internal_net ou public_net ausentes no compose."
        FAILED=1
    fi

    # Mutante: validar sintaxe oficial do compose
    if command -v docker >/dev/null 2>&1; then
        if docker compose -f "$FORGEJO_COMPOSE" config >/dev/null 2>&1; then
            echo "OK: Sintaxe do compose.yml do Forgejo validada com 'docker compose config'."
        else
            echo "FALHA: docker compose config falhou ao validar $FORGEJO_COMPOSE."
            FAILED=1
        fi
    fi
fi

# 5. Validar Caddyfile do Obizero
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    FAILED=1
else
    if ! grep -q "gambi.2lp.in" "$OBIZERO_CADDYFILE"; then
        echo "FALHA: Domínio canônico gambi.2lp.in ausente no Caddyfile do obizero."
        FAILED=1
    else
        echo "OK: Domínio canônico gambi.2lp.in presente no Caddyfile do obizero."
    fi

    if grep -q "git.2lp.in" "$OBIZERO_CADDYFILE"; then
        echo "FALHA: Domínio legado git.2lp.in ainda presente no Caddyfile do obizero (deve falhar para fail-fast)."
        FAILED=1
    else
        echo "OK: Domínio legado git.2lp.in removido do obizero."
    fi

    if ! grep -q "reverse_proxy forgejo:3000" "$OBIZERO_CADDYFILE"; then
        echo "FALHA: Diretiva 'reverse_proxy forgejo:3000' ausente no Caddyfile do obizero."
        FAILED=1
    fi

    # Mutante: garantir que gambi.2lp.in NÃO possui restrição 'import vpn_only'
    if sed -n '/gambi\.2lp\.in/,/}/p' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
        echo "FALHA: gambi.2lp.in no obizero não deve conter 'import vpn_only' para permitir acesso público."
        FAILED=1
    else
        echo "OK: gambi.2lp.in configurado sem restrição vpn_only para permitir acesso público."
    fi

    if command -v docker >/dev/null 2>&1; then
        if docker run --rm -e CF_TOKEN=0000000000000000000000000000000000000000 -v "$OBIZERO_CADDYFILE:/etc/caddy/Caddyfile" caddy:custom-cloudflare caddy adapt --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
            echo "OK: Sintaxe do Caddyfile do obizero validada via 'caddy adapt'."
        else
            echo "FALHA: caddy adapt falhou para $OBIZERO_CADDYFILE."
            FAILED=1
        fi
    fi
fi

# 6. Validar Caddyfile do Obione (Proxy Edge Público)
if [[ ! -f "$OBIONE_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIONE_CADDYFILE não encontrado."
    FAILED=1
else
    if ! grep -q "gambi.2lp.in" "$OBIONE_CADDYFILE"; then
        echo "FALHA: Rota canônica gambi.2lp.in ausente no Caddy Edge do obione."
        FAILED=1
    else
        echo "OK: Rota canônica gambi.2lp.in declarada no Caddy Edge do obione."
    fi

    if grep -q "git.2lp.in" "$OBIONE_CADDYFILE"; then
        echo "FALHA: Rota legada git.2lp.in ainda presente no Caddy Edge do obione."
        FAILED=1
    else
        echo "OK: Rota legada git.2lp.in removida do obione."
    fi

    if ! grep -qE "reverse_proxy.*(100\.69\.210\.39|OBIZERO_TAILSCALE_IP)" "$OBIONE_CADDYFILE"; then
        echo "FALHA: reverse_proxy para IP Tailscale do obizero ausente no obione."
        FAILED=1
    fi

    if command -v docker >/dev/null 2>&1; then
        if docker run --rm -v "$OBIONE_CADDYFILE:/etc/caddy/Caddyfile" caddy:alpine caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
            echo "OK: Sintaxe do Caddyfile do obione validada via 'caddy validate'."
        else
            echo "FALHA: caddy validate falhou para $OBIONE_CADDYFILE."
            FAILED=1
        fi
    fi
fi

# 7. Validar Split-Horizon DNS
if [[ ! -f "$DNSMASQ_CONF" ]]; then
    echo "ERRO: Arquivo $DNSMASQ_CONF não encontrado."
    FAILED=1
else
    if ! grep -qE "host-record=gambi\.2lp\.in,100\.69\.210\.39" "$DNSMASQ_CONF"; then
        echo "FALHA: Registro host-record para gambi.2lp.in ausente em dnsmasq.conf."
        FAILED=1
    else
        echo "OK: Resolução interna de gambi.2lp.in configurada no dnsmasq."
    fi

    if grep -qE "host-record=git\.2lp\.in,100\.69\.210\.39" "$DNSMASQ_CONF"; then
        echo "FALHA: Registro legado git.2lp.in ainda presente em dnsmasq.conf."
        FAILED=1
    else
        echo "OK: Registro legado git.2lp.in removido do dnsmasq."
    fi

    if ! grep -qE "host-record=git\.lumen\.pink,100\.69\.210\.39" "$DNSMASQ_CONF"; then
        echo "FALHA: Registro host-record para git.lumen.pink ausente em dnsmasq.conf."
        FAILED=1
    else
        echo "OK: Resolução interna de git.lumen.pink configurada no dnsmasq."
    fi

    if command -v docker >/dev/null 2>&1; then
        if docker run --rm -v "$DNSMASQ_CONF:/etc/dnsmasq.conf:ro" strm/dnsmasq:latest --test 2>&1 | grep -q 'syntax check OK'; then
            echo "OK: Sintaxe do dnsmasq.conf validada via container oficial."
        else
            echo "FALHA: Validação sintática do dnsmasq falhou."
            FAILED=1
        fi
    fi
fi

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as verificações e validações de mutação passaram com sucesso)"
exit 0
