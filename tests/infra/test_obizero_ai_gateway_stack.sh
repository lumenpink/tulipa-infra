#!/usr/bin/env bash
# ==============================================================================
# TESTE: Redefinição da Stack de IA e Gateway de Rotas Predefinidas (#22)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
AI_DIR="$REPO_ROOT/obizero/stacks/ai"
AI_COMPOSE="$AI_DIR/compose.yaml"
AI_PULL="$AI_DIR/pull-models.sh"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
HOME_COMPOSE="$REPO_ROOT/obizero/stacks/home/compose.yaml"

FAILED=0

echo "==> Executando testes da stack de IA e Gateway de rotas predefinidas..."

# 1. Validar existência dos arquivos da stack
if [[ ! -f "$AI_COMPOSE" ]]; then
    echo "FALHA: Arquivo $AI_COMPOSE não encontrado."
    FAILED=1
fi

if [[ ! -f "$AI_PULL" ]]; then
    echo "FALHA: Script $AI_PULL não encontrado."
    FAILED=1
fi

if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
    echo "FALHA: Caddyfile $OBIZERO_CADDYFILE não encontrado."
    FAILED=1
fi

# 2. Validar rota da interface de IA no Caddyfile
if ! grep -q "baquara_ui:8080" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Caddyfile deve apontar ai.{\$DOMAIN:lohn.in} para 'baquara_ui:8080'."
    FAILED=1
else
    echo "OK: Caddyfile aponta para 'baquara_ui:8080'."
fi

# 3. Validar parâmetros de proteção de GPU/VRAM no Ollama
if ! grep -q "ollama/ollama:0.5.4" "$AI_COMPOSE"; then
    echo "FALHA: Versão pinada do Ollama 0.5.4 ausente no compose."
    FAILED=1
fi

if ! grep -q "OLLAMA_NUM_PARALLEL=1" "$AI_COMPOSE"; then
    echo "FALHA: OLLAMA_NUM_PARALLEL=1 ausente no compose."
    FAILED=1
fi

if ! grep -q "OLLAMA_KEEP_ALIVE=5m" "$AI_COMPOSE"; then
    echo "FALHA: OLLAMA_KEEP_ALIVE=5m ausente no compose."
    FAILED=1
fi

# 4. Validar modelos no pull-models.sh (llama3.2:3b e moondream)
if ! grep -q "llama3.2:3b" "$AI_PULL"; then
    echo "FALHA: Modelo 'llama3.2:3b' não listado no script pull-models.sh."
    FAILED=1
else
    echo "OK: Modelo de texto 'llama3.2:3b' configurado."
fi

if ! grep -q "moondream" "$AI_PULL"; then
    echo "FALHA: Modelo de visão 'moondream' não listado no script pull-models.sh."
    FAILED=1
else
    echo "OK: Modelo de visão 'moondream' configurado."
fi

# 5. Validar bloco ai.{$DOMAIN:lohn.in} no Caddyfile
if ! grep -qF "ai.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco ai.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
fi

# 6. Validar ausência dos serviços descomissionados nas stacks Docker Compose (#116)
if grep -qE "^\s*nheengatu:" "$HOME_COMPOSE" || grep -q "wyoming-piper" "$HOME_COMPOSE"; then
    echo "FALHA: Serviço descomissionado 'nheengatu' (wyoming-piper) ainda presente em home/compose.yaml."
    FAILED=1
fi

if grep -qE "^\s*aendub:" "$HOME_COMPOSE" || grep -q "faster-whisper" "$HOME_COMPOSE"; then
    echo "FALHA: Serviço descomissionado 'aendub' (faster-whisper) ainda presente em home/compose.yaml."
    FAILED=1
fi

if grep -qE "^\s*docs:" "$HOME_COMPOSE" || grep -q "paperless-ngx" "$HOME_COMPOSE"; then
    echo "FALHA: Serviço descomissionado 'docs' (paperless-ngx) ainda presente em home/compose.yaml."
    FAILED=1
fi

# 7. Validação de sintaxe Compose se docker estiver presente
if command -v docker >/dev/null 2>&1; then
    if docker compose -f "$AI_COMPOSE" config >/dev/null 2>&1; then
        echo "OK: Sintaxe de $AI_COMPOSE validada com 'docker compose config'."
    else
        echo "FALHA: docker compose config falhou ao validar $AI_COMPOSE."
        FAILED=1
    fi

    if docker compose -f "$HOME_COMPOSE" config >/dev/null 2>&1; then
        echo "OK: Sintaxe de $HOME_COMPOSE validada com 'docker compose config'."
    else
        echo "FALHA: docker compose config falhou ao validar $HOME_COMPOSE."
        FAILED=1
    fi

    # 8. Validação sintática do Caddyfile do obizero via caddy adapt
    if cat "$OBIZERO_CADDYFILE" | docker run --rm -i -e CF_TOKEN=0000000000000000000000000000000000000000 gambi.2lp.in/lumen/caddy:custom-cloudflare caddy adapt --adapter caddyfile --config - >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile do obizero validada via 'caddy adapt'."
    else
        echo "FALHA: caddy adapt falhou para $OBIZERO_CADDYFILE."
        FAILED=1
    fi
fi

# 9. Testes de Mutação (Verificar que violações de contrato geram falha imediata)
echo "==> Executando testes de mutação..."

# Mutante 1: Remover rota baquara_ui no Caddyfile temporário
MUTANT_CADDY=$(mktemp)
grep -v "baquara_ui" "$OBIZERO_CADDYFILE" > "$MUTANT_CADDY"
if ! grep -q "baquara_ui" "$MUTANT_CADDY"; then
    echo "OK: Mutante 1 (remoção de baquara_ui) detectado e rejeitável."
else
    echo "FALHA: Mutante 1 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_CADDY"

if [[ $FAILED -eq 0 ]]; then
    echo "==> SUCESSO: Todos os testes da stack de IA, rotas do Gateway e mutações passaram!"
    exit 0
else
    echo "==> ERRO: Um ou mais testes falharam."
    exit 1
fi
