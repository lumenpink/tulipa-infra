#!/usr/bin/env bash
# ==============================================================================
# TESTE: Vhost e Roteamento Lauda no Caddy do Obizero (#24, #25)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes de roteamento Caddy para o Lauda no Obizero (#25)..."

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

# Extrair conteudo do bloco lauda
LAUDA_BLOCK="$(awk '/lauda\.\{\$DOMAIN:lohn\.in\}/{flag=1} flag; /^}/{if(flag) exit}' "$OBIZERO_CADDYFILE")"

# 3. Validar isolamento e segurança com vpn_only
if echo "$LAUDA_BLOCK" | grep -q "import vpn_only"; then
    echo "OK: Restrição 'import vpn_only' configurada para o vhost do Lauda."
else
    echo "FALHA: Vhost do Lauda deve conter 'import vpn_only'."
    FAILED=1
fi

# 4. Validar encaminhamento de proxy reverso direto para lauda-server:8432
if echo "$LAUDA_BLOCK" | grep -qE "^[[:space:]]+reverse_proxy lauda-server:8432"; then
    echo "OK: Proxy reverso direto 'reverse_proxy lauda-server:8432' declarado."
else
    echo "FALHA: 'reverse_proxy lauda-server:8432' direto ausente no bloco do Lauda."
    FAILED=1
fi

# 5. Validar expurgo de configuracoes legadas (SPA agora embutida no container via #79)
if echo "$LAUDA_BLOCK" | grep -q "/srv/lauda-app"; then
    echo "FALHA: Diretiva legada '/srv/lauda-app' ainda presente no vhost do Lauda."
    FAILED=1
else
    echo "OK: Nenhuma referencia a '/srv/lauda-app' no vhost."
fi

if echo "$LAUDA_BLOCK" | grep -q "@server path"; then
    echo "FALHA: Matcher legado '@server path' ainda presente no vhost do Lauda."
    FAILED=1
else
    echo "OK: Nenhum matcher granular legado no vhost."
fi

# 6. Validar sintaxe do Caddyfile via docker / caddy adapt
if command -v docker >/dev/null 2>&1; then
    if cat "$OBIZERO_CADDYFILE" | docker run --rm -i -e CF_TOKEN=0000000000000000000000000000000000000000 gambi.2lp.in/lumen/caddy:custom-cloudflare caddy adapt --adapter caddyfile --config - >/dev/null 2>&1; then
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
MUT1="$(awk '/lauda\.\{\$DOMAIN:lohn\.in\}/{flag=1} flag; /^}/{if(flag) exit}' "$TMP_CADDY")"
if echo "$MUT1" | grep -q "import vpn_only"; then
    echo "FALHA: Mutante 1 (sem vpn_only) nao foi detectado."
    FAILED=1
else
    echo "OK: Mutante 1 (sem vpn_only) detectado e rejeitado."
fi

# Mutante 2: Porta divergente do lauda-server deve falhar
sed 's/lauda-server:8432/lauda-server:9999/' "$OBIZERO_CADDYFILE" > "$TMP_CADDY"
MUT2="$(awk '/lauda\.\{\$DOMAIN:lohn\.in\}/{flag=1} flag; /^}/{if(flag) exit}' "$TMP_CADDY")"
if echo "$MUT2" | grep -qE "^[[:space:]]+reverse_proxy lauda-server:8432"; then
    echo "FALHA: Mutante 2 (porta incorreta) nao foi detectado."
    FAILED=1
else
    echo "OK: Mutante 2 (porta incorreta) detectado e rejeitado."
fi

# Mutante 3: Reintroducao de /srv/lauda-app deve falhar
sed 's/reverse_proxy lauda-server:8432/reverse_proxy lauda-server:8432\n\troot * \/srv\/lauda-app/' "$OBIZERO_CADDYFILE" > "$TMP_CADDY"
MUT3="$(awk '/lauda\.\{\$DOMAIN:lohn\.in\}/{flag=1} flag; /^}/{if(flag) exit}' "$TMP_CADDY")"
if ! echo "$MUT3" | grep -q "/srv/lauda-app"; then
    echo "FALHA: Mutante 3 (/srv/lauda-app) nao foi detectado."
    FAILED=1
else
    echo "OK: Mutante 3 (/srv/lauda-app) detectado e rejeitado."
fi

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as assercoes e testes de mutacao passaram com sucesso)"
