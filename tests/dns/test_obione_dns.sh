#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Split-Horizon DNS com Wildcard e IPv6 no obione
# Ticket: #7
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

DNS_COMPOSE="$REPO_ROOT/obione/stacks/dns/compose.yaml"
DNS_CONF="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"
CADDYFILE="$REPO_ROOT/obione/stacks/infra/static/caddy/Caddyfile"

assert_regex() {
    local file="$1"
    local pattern="$2"
    local desc="$3"

    if [ ! -f "$file" ]; then
        echo "  [ERRO] Arquivo não encontrado: $file"
        ERRORS=$((ERRORS + 1))
        return
    fi

    if grep -Eq "$pattern" "$file"; then
        echo "  [OK] $desc"
    else
        echo "  [ERRO] $desc (padrão '$pattern' ausente em $file)"
        ERRORS=$((ERRORS + 1))
    fi
}

assert_not_regex() {
    local file="$1"
    local pattern="$2"
    local desc="$3"

    if [ ! -f "$file" ]; then
        echo "  [ERRO] Arquivo não encontrado: $file"
        ERRORS=$((ERRORS + 1))
        return
    fi

    if grep -Eq "$pattern" "$file"; then
        echo "  [ERRO] $desc (padrão '$pattern' não deveria estar presente em $file)"
        ERRORS=$((ERRORS + 1))
    else
        echo "  [OK] $desc"
    fi
}

echo "==> [TEST] Verificando bindings IPv4 e IPv6 no compose do DNS..."
assert_regex "$DNS_COMPOSE" '100\.124\.111\.43.*53:53/(udp|tcp)' "Porta 53 exposta em IPv4 da Tailscale"
assert_regex "$DNS_COMPOSE" '\[fd7a:115c:a1e0::a934:6f2c\]:53:53/udp' "Porta 53/udp exposta em IPv6 da Tailscale"
assert_regex "$DNS_COMPOSE" '\[fd7a:115c:a1e0::a934:6f2c\]:53:53/tcp' "Porta 53/tcp exposta em IPv6 da Tailscale"

echo "==> [TEST] Verificando diretivas wildcard no dnsmasq.conf..."
assert_regex "$DNS_CONF" '^address=/\.lohn\.in/100\.69\.210\.39$' "Wildcard .lohn.in estritamente para IPv4 do obizero"
assert_regex "$DNS_CONF" '^address=/\.lohn\.in/fd7a:115c:a1e0::b432:d227$' "Wildcard .lohn.in estritamente para IPv6 do obizero"

echo "==> [TEST] Verificando exceções de maior precedência no dnsmasq.conf..."
assert_regex "$DNS_CONF" '^host-record=2lp\.in,100\.90\.43\.39,fd7a:115c:a1e0::aa34:2b28$' "Exceção 2lp.in no obitwo preservada"
assert_regex "$DNS_CONF" '^host-record=gambi\.2lp\.in,100\.69\.210\.39,fd7a:115c:a1e0::b432:d227$' "Registro gambi.2lp.in presente no obizero"
assert_not_regex "$DNS_CONF" 'git\.2lp\.in' "Registro legado git.2lp.in ausente no dnsmasq"
assert_not_regex "$DNS_CONF" 'dockge\.lohn\.in' "Registro obsoleto dockge.lohn.in ausente no obione"

echo "==> [TEST] Verificando upstreams de DNS público..."
assert_regex "$DNS_CONF" '^server=1\.1\.1\.1$' "Upstream Cloudflare primário ativo"
assert_regex "$DNS_CONF" '^server=8\.8\.8\.8$' "Upstream Google secundário ativo"

echo "==> [TEST] Verificando saneamento do Caddyfile no obione..."
assert_not_regex "$CADDYFILE" '\*\.\{\$DOMAIN:lohn\.in\}' "Bloco wildcard inválido ausente do Caddyfile"

echo "==> [TEST] Validando sintaxe da configuração do dnsmasq via container..."
if cat "$DNS_CONF" | docker run --rm -i strm/dnsmasq:latest --test -C /dev/stdin 2>&1 | grep -q 'syntax check OK'; then
    echo "  [OK] Sintaxe do dnsmasq validada com sucesso pelo binário oficial"
else
    echo "  [ERRO] Validação sintática do dnsmasq falhou"
    ERRORS=$((ERRORS + 1))
fi

echo "=============================================================================="
if [ "$ERRORS" -gt 0 ]; then
    echo "RESULTADO: $ERRORS erro(s) encontrado(s). Teste FALHOU (RED)."
    exit 1
else
    echo "RESULTADO: Todos os testes passaram com sucesso (GREEN)."
    exit 0
fi
