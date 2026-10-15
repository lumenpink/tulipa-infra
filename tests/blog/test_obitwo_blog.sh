#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Validação de Healthcheck do indieinabox_cron no obitwo
# Ticket: #12
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

COMPOSE_FILE="$REPO_ROOT/obitwo/stacks/blog/compose.yml"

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

echo "==> [TEST] Verificando integridade da stack do blog..."
assert_regex "$COMPOSE_FILE" '^[[:space:]]*cron:' "Serviço cron declarado"
assert_regex "$COMPOSE_FILE" 'container_name:[[:space:]]*indieinabox_cron' "Container indieinabox_cron declarado"

echo "==> [TEST] Verificando sobrescrita de healthcheck para o cron..."
# Extrai o bloco do serviço cron e verifica a presença da seção healthcheck e do comando pgrep
if awk '/^[[:space:]]*cron:/,/^[[:space:]]*[a-zA-Z0-9_-]+:/' "$COMPOSE_FILE" | grep -Eq '^[[:space:]]*healthcheck:'; then
    echo "  [OK] Seção healthcheck presente no serviço cron"
else
    echo "  [ERRO] Seção healthcheck ausente no serviço cron em $COMPOSE_FILE"
    ERRORS=$((ERRORS + 1))
fi

if awk '/^[[:space:]]*cron:/,/^[[:space:]]*[a-zA-Z0-9_-]+:/' "$COMPOSE_FILE" | grep -Eq 'pgrep -f cron'; then
    echo "  [OK] Healthcheck configurado com comando nativo pgrep -f cron"
else
    echo "  [ERRO] Comando pgrep -f cron ausente no healthcheck do cron"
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
