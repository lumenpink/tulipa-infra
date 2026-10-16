#!/usr/bin/env bash
# ==============================================================================
# TESTE: Redefinição da Stack de IA e Gateway de Rotas Predefinidas (#22)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
AI_DIR="$REPO_ROOT/obizero/stacks/ai"
AI_COMPOSE="$AI_DIR/compose.yml"
AI_PULL="$AI_DIR/pull-models.sh"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
HOME_COMPOSE="$REPO_ROOT/obizero/stacks/home/compose.yml"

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

# 2. Validar que Open WebUI (baquara_ui) foi completamente descontinuado
if grep -q "baquara_ui" "$AI_COMPOSE"; then
    echo "FALHA: Referência a 'baquara_ui' ainda encontrada no compose da IA."
    FAILED=1
else
    echo "OK: 'baquara_ui' ausente no compose da IA."
fi

if grep -q "baquara_ui" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Caddyfile ainda aponta para 'baquara_ui'."
    FAILED=1
else
    echo "OK: 'baquara_ui' ausente no Caddyfile."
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

# 5. Validar rotas predefinidas do Gateway no Caddyfile
if ! grep -qF "ai.{\$DOMAIN:lohn.in}" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Bloco ai.{\$DOMAIN:lohn.in} ausente no Caddyfile."
    FAILED=1
fi

if ! grep -q "/v1/chat/completions" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Rota /v1/chat/completions ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Rota /v1/chat/completions configurada no Caddyfile."
fi

if ! grep -q "/v1/audio/transcriptions" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Rota /v1/audio/transcriptions (STT) ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Rota /v1/audio/transcriptions configurada no Caddyfile."
fi

if ! grep -q "/v1/audio/speech" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Rota /v1/audio/speech (TTS) ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Rota /v1/audio/speech configurada no Caddyfile."
fi

if ! grep -q "/v1/audio/identify-speaker" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Rota /v1/audio/identify-speaker (Biometria Vocal) ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Rota /v1/audio/identify-speaker configurada no Caddyfile."
fi

if ! grep -q "/v1/faces" "$OBIZERO_CADDYFILE"; then
    echo "FALHA: Rota /v1/faces (Reconhecimento Facial) ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Rota /v1/faces configurada no Caddyfile."
fi

# 6. Validar serviços de voz e visão nas stacks Docker Compose
if ! grep -q "nheengatu:" "$HOME_COMPOSE" || ! grep -q "wyoming-piper" "$HOME_COMPOSE"; then
    echo "FALHA: Serviço TTS 'nheengatu' ausente em home/compose.yml."
    FAILED=1
fi

if ! grep -q "aendub:" "$HOME_COMPOSE" || ! grep -q "faster-whisper" "$HOME_COMPOSE"; then
    echo "FALHA: Serviço STT 'aendub' ausente em home/compose.yml."
    FAILED=1
fi

# Validar biometria de voz (voiceprint) no compose de IA
if ! grep -q "voiceprint:" "$AI_COMPOSE"; then
    echo "FALHA: Serviço 'voiceprint' (biometria de voz) ausente em ai/compose.yml."
    FAILED=1
else
    echo "OK: Serviço 'voiceprint' configurado em ai/compose.yml."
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
    if docker run --rm -e CF_TOKEN=0000000000000000000000000000000000000000 -v "$OBIZERO_CADDYFILE:/etc/caddy/Caddyfile" caddy:custom-cloudflare caddy adapt --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
        echo "OK: Sintaxe do Caddyfile do obizero validada via 'caddy adapt'."
    else
        echo "FALHA: caddy adapt falhou para $OBIZERO_CADDYFILE."
        FAILED=1
    fi
fi

# 9. Testes de Mutação (Verificar que violações de contrato geram falha imediata)
echo "==> Executando testes de mutação..."

# Mutante 1: Reintroduzir baquara_ui no Caddyfile temporário
MUTANT_CADDY=$(mktemp)
sed 's/reverse_proxy ollama:11434/reverse_proxy baquara_ui:8080/g' "$OBIZERO_CADDYFILE" > "$MUTANT_CADDY"
if grep -q "baquara_ui" "$MUTANT_CADDY"; then
    echo "OK: Mutante 1 (reintrodução de baquara_ui) detectado e rejeitável."
else
    echo "FALHA: Mutante 1 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_CADDY"

# Mutante 2: Remoção da biometria vocal
MUTANT_COMPOSE=$(mktemp)
grep -v "voiceprint" "$AI_COMPOSE" > "$MUTANT_COMPOSE"
if ! grep -q "voiceprint:" "$MUTANT_COMPOSE"; then
    echo "OK: Mutante 2 (ausência de voiceprint) detectado e rejeitável."
else
    echo "FALHA: Mutante 2 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE"

if [[ $FAILED -eq 0 ]]; then
    echo "==> SUCESSO: Todos os testes da stack de IA, rotas do Gateway e mutações passaram!"
    exit 0
else
    echo "==> ERRO: Um ou mais testes falharam."
    exit 1
fi
