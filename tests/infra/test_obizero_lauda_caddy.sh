#!/usr/bin/env bash
# ==============================================================================
# TESTE: Vhost e Roteamento Lauda no Caddy do Obizero (#24)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes de roteamento Caddy para o Lauda no Obizero..."

# 1. Validar existência do Caddyfile
if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "ERRO: Arquivo $OBIZERO_CADDYFILE não encontrado."
    exit 1
fi

# 2. Validar presença do vhost lauda
if ! grep -qF "lauda.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco 'lauda.{\$DOMAIN:lohn.in}' ausente no Caddyfile do Obizero."
    FAILED=1
else
    echo "OK: Bloco 'lauda.{\$DOMAIN:lohn.in}' presente no Caddyfile."
fi

# 3. Validar isolamento e segurança com vpn_only
if awk '/lauda\.\{\$DOMAIN:lohn\.in\}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE" | grep -q "import vpn_only"; then
    echo "OK: Restrição 'import vpn_only' configurada para o vhost do Lauda."
else
    echo "FALHA: Vhost do Lauda deve conter 'import vpn_only'."
    FAILED=1
fi

# 4. Validar encaminhamento de proxy para lauda-server:8432
if ! grep -q "reverse_proxy lauda-server:8432" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: 'reverse_proxy lauda-server:8432' ausente no Caddyfile."
    FAILED=1
else
    echo "OK: 'reverse_proxy lauda-server:8432' declarado."
fi

# 5. Validar raiz e arquivos estáticos da SPA
if ! grep -q "root \* /srv/lauda-app" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Diretório raiz 'root * /srv/lauda-app' ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Diretório raiz '/srv/lauda-app' declarado."
fi

if ! grep -q "try_files {path} /index.html" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Fallback de SPA 'try_files {path} /index.html' ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Fallback de SPA 'try_files {path} /index.html' declarado."
fi

# 6. Validar sintaxe do Caddyfile via docker / caddy adapt
if command -v docker >/dev/null 2>&1; then
    if docker run --rm -e CF_TOKEN=0000000000000000000000000000000000000000 -v "$OBIZERO_CADDYFILE:/etc/caddy/Caddyfile" caddy:custom-cloudflare caddy adapt --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile validada via 'caddy adapt'."
    else
        echo "FALHA: caddy adapt falhou ao validar $OBIZERO_CADDYFILE."
        FAILED=1
    fi
fi

# 7. Testes de Mutacao (Sensibilidade e Rejeicao Estrita)
echo "==> Executando testes de mutacao..."
TMP_CADDY="$(mktemp)"
trap 'rm -f "$TMP_CADDY"' EXIT

# Mutante 1: Ausencia de import vpn_only deve falhar
sed '/import vpn_only/d' "$OBIZERO_CADDYFILE" > "$TMP_CADDY"
if awk '/lauda\.\{\$DOMAIN:lohn\.in\}/{flag=1} flag; /^}/{if(flag) exit}' "$TMP_CADDY" | grep -q "import vpn_only"; then
    echo "FALHA: Teste de mutacao falhou: mutante sem vpn_only nao foi detectado."
    FAILED=1
else
    echo "OK: Mutante 1 (sem vpn_only) detectado e rejeitado."
fi

# Mutante 2: Porta divergente do lauda-server deve falhar
sed 's/lauda-server:8432/lauda-server:9999/' "$OBIZERO_CADDYFILE" > "$TMP_CADDY"
if grep -q "reverse_proxy lauda-server:8432" "$TMP_CADDY"; then
    echo "FALHA: Teste de mutacao falhou: mutante com porta 9999 nao foi detectado."
    FAILED=1
else
    echo "OK: Mutante 2 (porta incorreta) detectado e rejeitado."
fi

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as assercoes e testes de mutacao passaram com sucesso)"
