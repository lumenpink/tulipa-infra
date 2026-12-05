#!/usr/bin/env bash
# ==============================================================================
# TEST SUITE: Remoção do WeTTY e Integridade da Stack FileBrowser no obizero
# Ticket: #8
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ERRORS=0

COMPOSE_FILE="$REPO_ROOT/obizero/stacks/filebrowser/compose.yaml"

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

echo "==> [TEST] Verificando integridade do serviço filebrowser..."
assert_regex "$COMPOSE_FILE" '^[[:space:]]*filebrowser:' "Serviço filebrowser declarado"
assert_regex "$COMPOSE_FILE" 'image:[[:space:]]*filebrowser/filebrowser' "Imagem oficial filebrowser declarada"
assert_regex "$COMPOSE_FILE" '"8082:80"' "Mapeamento de porta 8082:80 preservado"
assert_regex "$COMPOSE_FILE" '/home/lumen:/srv' "Volume /srv montado para usuário lumen"
assert_regex "$COMPOSE_FILE" '\./data/filebrowser\.db:/database/filebrowser\.db' "Volume da base de dados sqlite preservado"

echo "==> [TEST] Verificando remoção do serviço terminal (WeTTY)..."
assert_not_regex "$COMPOSE_FILE" '^[[:space:]]*terminal:' "Serviço terminal ausente do compose"
assert_not_regex "$COMPOSE_FILE" 'wettyoss/wetty' "Imagem wettyoss/wetty ausente do compose"
assert_not_regex "$COMPOSE_FILE" 'web-terminal' "Container web-terminal ausente do compose"
assert_not_regex "$COMPOSE_FILE" '3002:3000' "Porta 3002 liberada (ausente do compose)"
assert_not_regex "$COMPOSE_FILE" 'host\.docker\.internal' "extra_hosts órfão ausente do compose"

echo "==> [TEST] Validando sintaxe da composição com docker compose config..."
if docker compose -f "$COMPOSE_FILE" config --quiet 2>&1; then
    echo "  [OK] Sintaxe do compose válida segundo a engine Docker"
else
    echo "  [ERRO] Falha de validação estrutural do compose"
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
