#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Split-Horizon DNS com Wildcard e IPv6 no obione
# Ticket: #7
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

DNS_COMPOSE="$REPO_ROOT/obione/stacks/dns/compose.yml"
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
assert_regex "$DNS_CONF" '^address=/\.lohn\.in/100\.69\.210\.39' "Wildcard .lohn.in para IPv4 do obizero"
assert_regex "$DNS_CONF" '^address=/\.lohn\.in/fd7a:115c:a1e0::b432:d227' "Wildcard .lohn.in para IPv6 do obizero"

echo "==> [TEST] Verificando exceções de maior precedência no dnsmasq.conf..."
assert_regex "$DNS_CONF" '^host-record=dockge\.lohn\.in,100\.124\.111\.43,fd7a:115c:a1e0::a934:6f2c' "Exceção dockge.lohn.in no obione preservada"

echo "==> [TEST] Verificando saneamento do Caddyfile no obione..."
assert_not_regex "$CADDYFILE" '\*\.\{\$DOMAIN:lohn\.in\}' "Bloco wildcard inválido ausente do Caddyfile"

echo "=============================================================================="
if [ "$ERRORS" -gt 0 ]; then
    echo "RESULTADO: $ERRORS erro(s) encontrado(s). Teste FALHOU (RED)."
    exit 1
else
    echo "RESULTADO: Todos os testes passaram com sucesso (GREEN)."
    exit 0
fi
