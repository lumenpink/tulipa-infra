#!/usr/bin/env bash
# ==============================================================================
# TESTE: Página Genérica de Status para o Nó Obione (#10)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HTML_FILE="$REPO_ROOT/obione/stacks/infra/static/www/index.html"
COMPOSE_FILE="$REPO_ROOT/obione/stacks/infra/compose.yml"
CADDYFILE="$REPO_ROOT/obione/stacks/infra/static/caddy/Caddyfile"

FAILED=0

echo "==> Executando testes da página de status genérica no obione..."

# 1. Validar existência do arquivo HTML estático
if [[ ! -f "$HTML_FILE" ]]; then
    echo "FALHA: Arquivo $HTML_FILE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo HTML estático existe."

    # 2. Validar estrutura semântica básica do HTML
    if ! grep -qi "<!doctype html>" "$HTML_FILE"; then
        echo "FALHA: <!DOCTYPE html> ausente no HTML."
        FAILED=1
    fi

    if ! grep -qi '<meta charset="utf-8">' "$HTML_FILE"; then
        echo "FALHA: Meta charset UTF-8 ausente no HTML."
        FAILED=1
    fi

    if ! grep -qi 'name="viewport"' "$HTML_FILE"; then
        echo "FALHA: Meta viewport responsiva ausente no HTML."
        FAILED=1
    fi

    if ! grep -q "System Operational" "$HTML_FILE"; then
        echo "FALHA: Mensagem 'System Operational' ausente no HTML."
        FAILED=1
    fi

    # 3. Barreira Estrita de Não-Vazamento (Obscuridade Total)
    SENSITIVE_TERMS=("obione" "obizero" "obitwo" "baquara" "lohn" "lumen" "postfix" "dnsmasq" "dockge" "caddy" "tailscale")
    for term in "${SENSITIVE_TERMS[@]}"; do
        if grep -qi "$term" "$HTML_FILE"; then
            echo "FALHA DE SEGURANÇA: Termo sensível '$term' vazado no arquivo $HTML_FILE."
            FAILED=1
        fi
    done

    # Mutante: Proibir vazamento de endereços IP no HTML
    if grep -qE "[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}" "$HTML_FILE"; then
        echo "FALHA DE SEGURANÇA: Endereço IP encontrado no HTML."
        FAILED=1
    fi

    # Mutante: Proibir carregamento de recursos externos (CDNs, scripts remotos)
    if grep -qiE "(https?://|<script)" "$HTML_FILE"; then
        echo "FALHA DE SEGURANÇA: Dependência externa ou tag <script> encontrada no HTML."
        FAILED=1
    fi

    echo "OK: Verificação de obscuridade total e segurança aprovada no HTML."
fi

# 4. Validar montagem do volume no compose.yml
if [[ ! -f "$COMPOSE_FILE" ]]; then
    echo "ERRO: Arquivo $COMPOSE_FILE não encontrado."
    exit 1
fi

if ! grep -qE "\./static/www:/usr/share/caddy:ro" "$COMPOSE_FILE"; then
    echo "FALHA: Montagem './static/www:/usr/share/caddy:ro' ausente em $COMPOSE_FILE."
    FAILED=1
else
    echo "OK: Volume estático montado como somente leitura no compose.yml."
fi

if command -v docker >/dev/null 2>&1; then
    if docker compose -f "$COMPOSE_FILE" config >/dev/null 2>&1; then
        echo "OK: Sintaxe do compose.yml validada com 'docker compose config'."
    else
        echo "FALHA: docker compose config falhou ao validar $COMPOSE_FILE."
        FAILED=1
    fi
fi

# 5. Validar declaração de rota e cabeçalhos no Caddyfile
if [[ ! -f "$CADDYFILE" ]]; then
    echo "ERRO: Arquivo $CADDYFILE não encontrado."
    exit 1
fi

if ! grep -qE "^\s*:80\s*\{" "$CADDYFILE"; then
    echo "FALHA: Bloco de captura ':80 {' ausente em $CADDYFILE."
    FAILED=1
else
    echo "OK: Bloco de captura ':80' declarado no Caddyfile."
fi

if ! grep -qE "root\s+\*\s+/usr/share/caddy" "$CADDYFILE"; then
    echo "FALHA: Diretiva 'root * /usr/share/caddy' ausente no Caddyfile."
    FAILED=1
fi

if ! grep -q "file_server" "$CADDYFILE"; then
    echo "FALHA: Diretiva 'file_server' ausente no Caddyfile."
    FAILED=1
fi

if ! grep -q -- "-Server" "$CADDYFILE"; then
    echo "FALHA: Supressão do cabeçalho Server (-Server) ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Cabeçalho Server suprimido (-Server)."
fi

if ! grep -q "X-Content-Type-Options" "$CADDYFILE" || ! grep -q "X-Frame-Options" "$CADDYFILE"; then
    echo "FALHA: Cabeçalhos de segurança (X-Content-Type-Options / X-Frame-Options) ausentes no Caddyfile."
    FAILED=1
fi

if ! grep -q "Referrer-Policy" "$CADDYFILE" || ! grep -q "Content-Security-Policy" "$CADDYFILE"; then
    echo "FALHA: Cabeçalhos Referrer-Policy ou CSP ausentes no Caddyfile."
    FAILED=1
else
    echo "OK: Cabeçalhos estritos de segurança declarados no Caddyfile."
fi

if command -v docker >/dev/null 2>&1; then
    if docker run --rm -v "$CADDYFILE:/etc/caddy/Caddyfile" caddy:alpine caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile validada via 'caddy validate'."
    else
        echo "FALHA: 'caddy validate' falhou ao validar $CADDYFILE."
        FAILED=1
    fi
fi

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções e mutações passaram com sucesso)"
exit 0
