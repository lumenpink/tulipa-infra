#!/usr/bin/env bash
# ==============================================================================
# TESTE: Descomissionamento Total do Dockge de Todas as Instâncias (#78)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OBITWO_INFRA_COMPOSE="$REPO_ROOT/obitwo/stacks/infra/compose.yaml"
OBITWO_CADDYFILE="$REPO_ROOT/obitwo/stacks/infra/static/caddy/Caddyfile"
SHARED_RUN_CONTAINERS="$REPO_ROOT/shared/run_base_containers.sh"
OBIONE_DNS_CONF="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"
HOMEPAGE_SERVICES="$REPO_ROOT/obizero/stacks/infra/static/homepage/services.yaml"
DATA_DOCKGE_DIR="$REPO_ROOT/data/dockge"

FAILED=0

echo "==> [TEST #78] Verificando ausência do Dockge em todas as instâncias..."

# 1. Validar ausência no obitwo compose.yml
if [[ -f "$OBITWO_INFRA_COMPOSE" ]]; then
    if grep -qE "^\s*dockge:" "$OBITWO_INFRA_COMPOSE"; then
        echo "FALHA: Serviço 'dockge:' ainda declarado em $OBITWO_INFRA_COMPOSE."
        FAILED=1
    else
        echo "OK: Serviço 'dockge:' ausente em $OBITWO_INFRA_COMPOSE."
    fi

    if grep -q "louislam/dockge" "$OBITWO_INFRA_COMPOSE"; then
        echo "FALHA: Imagem 'louislam/dockge' referenciada em $OBITWO_INFRA_COMPOSE."
        FAILED=1
    else
        echo "OK: Imagem 'louislam/dockge' ausente em $OBITWO_INFRA_COMPOSE."
    fi
fi

# 2. Validar ausência no obitwo Caddyfile
if [[ -f "$OBITWO_CADDYFILE" ]]; then
    if grep -q "dockge:5001" "$OBITWO_CADDYFILE" || grep -q "dockge\." "$OBITWO_CADDYFILE"; then
        echo "FALHA: Rota de proxy para o dockge ainda presente em $OBITWO_CADDYFILE."
        FAILED=1
    else
        echo "OK: Rotas do dockge ausentes em $OBITWO_CADDYFILE."
    fi
fi

# 3. Validar script base compartilhado
if [[ -f "$SHARED_RUN_CONTAINERS" ]]; then
    if grep -qi "dockge" "$SHARED_RUN_CONTAINERS"; then
        echo "FALHA: Referência a container dockge encontrada em $SHARED_RUN_CONTAINERS."
        FAILED=1
    else
        echo "OK: Nenhuma menção a dockge em $SHARED_RUN_CONTAINERS."
    fi
fi

# 4. Validar dnsmasq no obione
if [[ -f "$OBIONE_DNS_CONF" ]]; then
    if grep -qi "dockge" "$OBIONE_DNS_CONF"; then
        echo "FALHA: Registro host-record para dockge encontrado em $OBIONE_DNS_CONF."
        FAILED=1
    else
        echo "OK: Registros de dockge ausentes do dnsmasq.conf."
    fi
fi

# 5. Validar serviços da Homepage no obizero
if [[ -f "$HOMEPAGE_SERVICES" ]]; then
    if grep -qi "dockge" "$HOMEPAGE_SERVICES"; then
        echo "FALHA: Card(s) de serviço do Dockge encontrados em $HOMEPAGE_SERVICES."
        FAILED=1
    else
        echo "OK: Cards do Dockge ausentes da Homepage."
    fi
fi

# 6. Validar remoção do diretório residual de dados
if [[ -d "$DATA_DOCKGE_DIR" ]]; then
    echo "FALHA: Diretório residual $DATA_DOCKGE_DIR ainda existe no repositório."
    FAILED=1
else
    echo "OK: Diretório residual $DATA_DOCKGE_DIR ausente."
fi

# ==============================================================================
# FASE 7: TESTES DE MUTAÇÃO HERMÉTICOS
# ==============================================================================
# Mutante 1: Regressão reintroduzindo dockge: no compose de infra
MUTANT_COMPOSE=$(mktemp)
cat "$OBITWO_INFRA_COMPOSE" > "$MUTANT_COMPOSE"
echo "  dockge:" >> "$MUTANT_COMPOSE"
echo "    image: louislam/dockge:1" >> "$MUTANT_COMPOSE"

if grep -qE "^\s*dockge:" "$MUTANT_COMPOSE" && grep -q "louislam/dockge" "$MUTANT_COMPOSE"; then
    echo "OK: Mutante 1 (reinserção de dockge no compose) detectável pelo teste."
else
    echo "FALHA: Mutante 1 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE"

# Mutante 2: Regressão reintroduzindo vhost do dockge no Caddyfile
MUTANT_CADDY=$(mktemp)
cat "$OBITWO_CADDYFILE" > "$MUTANT_CADDY"
echo "dockge.example.com { reverse_proxy dockge:5001 }" >> "$MUTANT_CADDY"

if grep -q "dockge:5001" "$MUTANT_CADDY" || grep -q "dockge\." "$MUTANT_CADDY"; then
    echo "OK: Mutante 2 (reinserção de vhost dockge no Caddyfile) detectável pelo teste."
else
    echo "FALHA: Mutante 2 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_CADDY"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Dockge completamente expurgado de todas as instâncias e mutantes mortos)"
exit 0
