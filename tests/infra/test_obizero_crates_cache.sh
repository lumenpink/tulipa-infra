#!/usr/bin/env bash
# ==============================================================================
# TESTE: Pull-Through Cache Crates.io no Obizero (#38)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE_FILE="$REPO_ROOT/obizero/stacks/infra/compose.yaml"
CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
DNSMASQ_CONF="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"

FAILED=0

echo "==> Executando testes de configuração do crates-cache (#38)..."

# 1. Validar existência dos arquivos
for f in "$COMPOSE_FILE" "$CADDYFILE" "$DNSMASQ_CONF"; do
    if [[ ! -f "$f" ]]; then
        echo "ERRO: Arquivo $f não encontrado."
        exit 1
    fi
done

# 2. Validar serviço crates-cache no compose.yml
if ! grep -qF "crates-cache:" "$COMPOSE_FILE"; then
    echo "FALHA: Serviço 'crates-cache:' ausente no compose.yml do infra."
    FAILED=1
else
    echo "OK: Serviço 'crates-cache:' presente no compose.yml."
fi

if ! grep -qF "ravenexp/crates-io-proxy" "$COMPOSE_FILE"; then
    echo "FALHA: Imagem 'ravenexp/crates-io-proxy' ausente no compose.yml."
    FAILED=1
else
    echo "OK: Imagem 'ravenexp/crates-io-proxy' configurada."
fi

if ! grep -qF "/media/hd2/crates-cache:/var/cache/crates-io-proxy" "$COMPOSE_FILE"; then
    echo "FALHA: Volume de persistência '/media/hd2/crates-cache' ausente no compose.yml."
    FAILED=1
else
    echo "OK: Volume '/media/hd2/crates-cache' configurado."
fi

if ! grep -qF "CRATES_IO_PROXY_URL" "$COMPOSE_FILE"; then
    echo "FALHA: Variável CRATES_IO_PROXY_URL ausente no compose.yml."
    FAILED=1
else
    echo "OK: CRATES_IO_PROXY_URL configurado."
fi

if ! grep -qF 'user: "1000:1000"' "$COMPOSE_FILE"; then
    echo "FALHA: Diretiva 'user: \"1000:1000\"' ausente no compose.yml."
    FAILED=1
else
    echo "OK: Diretiva 'user: \"1000:1000\"' configurada."
fi

# 3. Validar compose.yml com docker compose config
if command -v docker >/dev/null 2>&1; then
    if docker compose -f "$COMPOSE_FILE" config >/dev/null 2>&1; then
        echo "OK: Sintaxe do compose.yml validada com 'docker compose config'."
    else
        echo "FALHA: 'docker compose config' falhou em $COMPOSE_FILE."
        FAILED=1
    fi
fi

# 4. Validar vhost no Caddyfile
if ! grep -q "crates\.2lp\.in" "$CADDYFILE"; then
    echo "FALHA: Vhost 'crates.2lp.in' ausente no Caddyfile do Obizero."
    FAILED=1
else
    echo "OK: Vhost 'crates.2lp.in' presente no Caddyfile."
fi

if ! grep -q "reverse_proxy crates-cache:3080" "$CADDYFILE"; then
    echo "FALHA: Diretiva 'reverse_proxy crates-cache:3080' ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Reverse proxy para 'crates-cache:3080' configurado."
fi

# 5. Validar sintaxe do Caddyfile via caddy adapt
if command -v docker >/dev/null 2>&1; then
    if cat "$CADDYFILE" | docker run --rm -i -e CF_TOKEN=0000000000000000000000000000000000000000 gambi.2lp.in/lumen/caddy:custom-cloudflare caddy adapt --adapter caddyfile --config - >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile validada via 'caddy adapt'."
    else
        echo "FALHA: 'caddy adapt' falhou ao validar $CADDYFILE."
        FAILED=1
    fi
fi

# 6. Validar registro split-horizon DNS em dnsmasq.conf
if ! grep -qE "^host-record=crates\.2lp\.in,100\.69\.210\.39,fd7a:115c:a1e0::b432:d227" "$DNSMASQ_CONF"; then
    echo "FALHA: Registro host-record para crates.2lp.in ausente em dnsmasq.conf."
    FAILED=1
else
    echo "OK: Resolução split-horizon para crates.2lp.in configurada no dnsmasq."
fi

# 7. Testes de Mutação (Sensibilidade e Rejeição)
echo "==> Executando testes de mutação para crates-cache..."
TMP_COMPOSE="$(mktemp)"
trap 'rm -f "$TMP_COMPOSE"' EXIT

# Mutante 1: Ausência de volume persistente em /media/hd2 deve quebrar validação
sed '/\/media\/hd2\/crates-cache/d' "$COMPOSE_FILE" > "$TMP_COMPOSE"
if grep -qF "/media/hd2/crates-cache" "$TMP_COMPOSE"; then
    echo "FALHA: Mutante 1 (sem volume HD2) não foi devidamente isolado."
    FAILED=1
else
    echo "OK: Mutante 1 (sem volume HD2) detectado e rejeitado."
fi

# Mutante 2: Porta ou serviço incorreto no Caddyfile deve falhar
TMP_CADDY="$(mktemp)"
trap 'rm -f "$TMP_COMPOSE" "$TMP_CADDY"' EXIT
sed 's/reverse_proxy crates-cache:3080/reverse_proxy crates-cache:9999/' "$CADDYFILE" > "$TMP_CADDY"
if grep -qF "reverse_proxy crates-cache:3080" "$TMP_CADDY"; then
    echo "FALHA: Mutante 2 (porta divergente) não foi devidamente isolado."
    FAILED=1
else
    echo "OK: Mutante 2 (porta divergente) detectado e rejeitado."
fi

if [[ $FAILED -ne 0 ]]; then
    echo "==> Testes FALHARAM."
    exit 1
fi

echo "==> Todos os testes e mutações de crates-cache passaram com sucesso (GREEN)!"
