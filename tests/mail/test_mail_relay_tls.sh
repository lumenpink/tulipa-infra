#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Suporte a TLS Autocontido no Postfix do Obione
# Ticket: #5
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

CADDYFILE="$REPO_ROOT/obione/stacks/infra/static/caddy/Caddyfile"
COMPOSE="$REPO_ROOT/obione/stacks/mail-relay/compose.yaml"
MAIN_CF="$REPO_ROOT/obione/stacks/mail-relay/static/main.cf.template"
ENTRYPOINT="$REPO_ROOT/obione/stacks/mail-relay/static/entrypoint.sh"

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

echo "==> [TEST 1] Verificando endpoint de emissão ACME no Caddyfile do obione..."
assert_regex "$CADDYFILE" 'mx\.2lp\.in\s*\{' "Endpoint mx.2lp.in declarado no Caddyfile"

echo "==> [TEST 2] Verificando montagem de volume de certificados no compose.yml..."
assert_regex "$COMPOSE" '\.\./infra/data/caddy/caddy/certificates/acme-v02\.api\.letsencrypt\.org-directory/mx\.2lp\.in:/etc/postfix/certs:ro' "Volume de certificados Caddy montado em modo somente leitura"

echo "==> [TEST 3] Verificando diretivas TLS no main.cf.template..."
assert_regex "$MAIN_CF" '^smtpd_tls_security_level\s*=\s*may$' "STARTTLS oportunista (may) habilitado"
assert_regex "$MAIN_CF" '^smtpd_tls_cert_file\s*=\s*/etc/postfix/certs/mx\.2lp\.in\.crt$' "Caminho do certificado TLS configurado"
assert_regex "$MAIN_CF" '^smtpd_tls_key_file\s*=\s*/etc/postfix/certs/mx\.2lp\.in\.key$' "Caminho da chave privada TLS configurado"
assert_regex "$MAIN_CF" '^smtpd_tls_loglevel\s*=\s*1$' "Nível de auditoria TLS (loglevel 1) habilitado"

echo "==> [TEST 4] Verificando parâmetros de retenção de fila infinita no main.cf.template..."
assert_regex "$MAIN_CF" '^maximal_queue_lifetime\s*=\s*0$' "maximal_queue_lifetime configurado para 0"
assert_regex "$MAIN_CF" '^bounce_queue_lifetime\s*=\s*0$' "bounce_queue_lifetime configurado para 0"

echo "==> [TEST 5] Verificando rotina autocontida de recarga diária no entrypoint.sh..."
assert_regex "$ENTRYPOINT" 'sleep 86400' "Loop com intervalo de 24h (86400s) presente"
assert_regex "$ENTRYPOINT" 'postfix reload' "Comando postfix reload disparado periodicamente"

echo "=============================================================================="
if [ "$ERRORS" -gt 0 ]; then
    echo "RESULTADO: $ERRORS erro(s) encontrado(s). Teste FALHOU (RED)."
    exit 1
else
    echo "RESULTADO: Todos os testes passaram com sucesso (GREEN)."
    exit 0
fi
