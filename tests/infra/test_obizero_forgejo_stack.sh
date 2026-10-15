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

    # 3. Validar resiliência com create_host_path: false
    if ! grep -q "create_host_path:\s*false" "$FORGEJO_COMPOSE"; then
        echo "FALHA: Diretiva 'create_host_path: false' ausente no compose do Forgejo."
        FAILED=1
    else
        echo "OK: Diretiva 'create_host_path: false' presente para proteção de desconexão de HD."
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
fi

# 5. Validar Caddyfile do Obizero
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    FAILED=1
else
    if ! grep -q "git.2lp.in" "$OBIZERO_CADDYFILE"; then
        echo "FALHA: Domínio git.2lp.in ausente no Caddyfile do obizero."
        FAILED=1
    else
        echo "OK: Domínio git.2lp.in presente no Caddyfile do obizero."
    fi

    if ! grep -q "reverse_proxy forgejo:3000" "$OBIZERO_CADDYFILE"; then
        echo "FALHA: Diretiva 'reverse_proxy forgejo:3000' ausente no Caddyfile do obizero."
        FAILED=1
    fi
fi

# 6. Validar Caddyfile do Obione (Proxy Edge Público)
if [[ ! -f "$OBIONE_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIONE_CADDYFILE não encontrado."
    FAILED=1
else
    if ! grep -q "git.2lp.in" "$OBIONE_CADDYFILE"; then
        echo "FALHA: Rota git.2lp.in ausente no Caddy Edge do obione."
        FAILED=1
    else
        echo "OK: Rota git.2lp.in declarada no Caddy Edge do obione."
    fi

    if ! grep -qE "reverse_proxy.*(100\.69\.210\.39|OBIZERO_TAILSCALE_IP)" "$OBIONE_CADDYFILE"; then
        echo "FALHA: reverse_proxy para IP Tailscale do obizero ausente no obione."
        FAILED=1
    fi
fi

# 7. Validar Split-Horizon DNS
if [[ ! -f "$DNSMASQ_CONF" ]]; then
    echo "ERRO: Arquivo $DNSMASQ_CONF não encontrado."
    FAILED=1
else
    if ! grep -qE "host-record=git\.2lp\.in,100\.69\.210\.39" "$DNSMASQ_CONF"; then
        echo "FALHA: Registro host-record para git.2lp.in ausente em dnsmasq.conf."
        FAILED=1
    else
        echo "OK: Resolução interna de git.2lp.in configurada no dnsmasq."
    fi
fi

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED (Falhas detectadas conforme esperado antes da implementação)"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as verificações passaram com sucesso)"
exit 0
