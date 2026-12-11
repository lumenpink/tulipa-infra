#!/usr/bin/env bash
# ==============================================================================
# TESTE: Roteamento e exceção de token de serviço do Mocambo no Caddyfile (#115)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

extract_mocambo_block() {
    local file="$1"
    awk '/^mocambo\.\{\$DOMAIN:lohn\.in\} \{/{flag=1} flag; /^\}/{if(flag) exit}' "$file"
}

validate_mocambo_block() {
    local block="$1"

    if [[ -z "$block" ]]; then
        echo "FALHA: Bloco 'mocambo.{\$DOMAIN:lohn.in}' ausente."
        return 1
    fi

    if ! echo "$block" | grep -qE "^[[:space:]]+import vpn_only$"; then
        echo "FALHA: 'import vpn_only' ausente no bloco do Mocambo."
        return 1
    fi

    if ! echo "$block" | grep -qF '@service_token header Authorization "Bearer moca_svc_*"'; then
        echo "FALHA: Matcher '@service_token header Authorization \"Bearer moca_svc_*\"' ausente."
        return 1
    fi

    if ! echo "$block" | grep -qE "^[[:space:]]+handle @service_token \{"; then
        echo "FALHA: Bloco 'handle @service_token {' ausente."
        return 1
    fi

    if ! awk '/handle @service_token \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE "^[[:space:]]+reverse_proxy mocambo:8080$"; then
        echo "FALHA: 'reverse_proxy mocambo:8080' ausente dentro de 'handle @service_token'."
        return 1
    fi

    if ! echo "$block" | grep -qE "^[[:space:]]+handle /health \{"; then
        echo "FALHA: Bloco 'handle /health {' ausente."
        return 1
    fi

    if ! echo "$block" | grep -qE "^[[:space:]]+forward_auth aaa:9091 \{"; then
        echo "FALHA: 'forward_auth aaa:9091' ausente no fluxo padrão."
        return 1
    fi

    if echo "$block" | grep -qE "request_body|max_size"; then
        echo "FALHA: Limite de corpo ('request_body'/'max_size') não deve existir nesta rota."
        return 1
    fi

    local vpn_line svc_line auth_line
    vpn_line="$(echo "$block" | grep -nE "^[[:space:]]+import vpn_only$" | head -n1 | cut -d: -f1)"
    svc_line="$(echo "$block" | grep -nE "^[[:space:]]+handle @service_token \{" | head -n1 | cut -d: -f1)"
    auth_line="$(echo "$block" | grep -nE "^[[:space:]]+forward_auth aaa:9091 \{" | head -n1 | cut -d: -f1)"

    if [[ "$vpn_line" -ge "$svc_line" ]]; then
        echo "FALHA: 'import vpn_only' (linha $vpn_line) deve vir antes de 'handle @service_token' (linha $svc_line)."
        return 1
    fi

    if [[ "$svc_line" -ge "$auth_line" ]]; then
        echo "FALHA: 'handle @service_token' (linha $svc_line) deve vir antes de 'forward_auth aaa:9091' (linha $auth_line)."
        return 1
    fi

    return 0
}

echo "==> Executando testes do vhost mocambo.{\$DOMAIN:lohn.in} no Caddyfile do Obizero..."

if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "FALHA: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

MOCAMBO_BLOCK="$(extract_mocambo_block "$OBIZERO_CADDYFILE")"
if ! validate_mocambo_block "$MOCAMBO_BLOCK"; then
    FAILED=1
else
    echo "OK: Bloco mocambo.{\$DOMAIN:lohn.in} atende todos os critérios."
fi

# Testes de Mutação (Fase 7 DD-TDD)
echo "==> Executando testes de mutação..."

# Mutante 1: Remoção de @service_token deve falhar
MUT1="$(echo "$MOCAMBO_BLOCK" | grep -v '@service_token')"
if validate_mocambo_block "$MUT1" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 1: Remoção de @service_token não foi detectada."
    FAILED=1
else
    echo "OK: Mutante 1 (remoção de @service_token) detectado."
fi

# Mutante 2: Remoção de import vpn_only deve falhar
MUT2="$(echo "$MOCAMBO_BLOCK" | grep -v 'import vpn_only')"
if validate_mocambo_block "$MUT2" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 2: Remoção de import vpn_only não foi detectada."
    FAILED=1
else
    echo "OK: Mutante 2 (remoção de import vpn_only) detectado."
fi

# Mutante 3: handle @service_token movido para depois do forward_auth deve falhar
MUT3="$(echo "$MOCAMBO_BLOCK" | awk '
    /handle @service_token \{/ { in_svc=1; svc=$0 "\n"; next }
    in_svc { svc=svc $0 "\n"; if (/^[[:space:]]*\}/) { in_svc=0 } next }
    /handle_errors \{/ { printf "%s", svc }
    { print }
')"
if validate_mocambo_block "$MUT3" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 3: Inversão de ordem (handle @service_token após forward_auth) não foi detectada."
    FAILED=1
else
    echo "OK: Mutante 3 (handle @service_token após forward_auth) detectado."
fi

# Mutante 4: Introdução de limite de corpo (request_body) deve falhar
MUT4="$(echo "$MOCAMBO_BLOCK" | sed 's/import vpn_only/import vpn_only\n\trequest_body {\n\t\tmax_size 500MB\n\t}/')"
if validate_mocambo_block "$MUT4" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 4: Introdução de request_body/max_size não foi detectada."
    FAILED=1
else
    echo "OK: Mutante 4 (introdução de limite de corpo) detectado."
fi

if [[ $FAILED -ne 0 ]]; then
    echo "==> FALHA: Testes do Caddyfile do Mocambo reprovados."
    exit 1
fi

echo "==> SUCESSO: Todos os testes estáticos e de mutação do Caddyfile do Mocambo passaram."
