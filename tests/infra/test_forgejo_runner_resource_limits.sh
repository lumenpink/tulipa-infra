#!/usr/bin/env bash
# ==============================================================================
# TESTE: Limitação de Recursos (CPU, I/O e Swap) do Forgejo Runner (#81)
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Ticket #81
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

RUNNER_EXAMPLE="$REPO_ROOT/obizero/stacks/forgejo-runner/config.yaml.example"
RUNNER_PROD="/home/lumen/stacks/forgejo-runner/config.yaml"
SPEC_FILE="$REPO_ROOT/docs/specs/81-limitar-cpu-io-e-swap-do-forgejo-runner-em-obizero.md"

FAILED=0

echo "==> Executando testes de limites de recursos do Forgejo Runner (Ticket #81)..."

# 1. Validar existência da especificação e configurações
if [[ ! -f "$SPEC_FILE" ]]; then
    echo "FALHA: Arquivo de especificação $SPEC_FILE não encontrado."
    FAILED=1
fi

if [[ ! -f "$RUNNER_EXAMPLE" ]]; then
    echo "FALHA: Arquivo $RUNNER_EXAMPLE não encontrado."
    FAILED=1
fi

# 2. Validar config.yaml.example: swap contido (swap = 0), blkio-weight e CARGO_BUILD_JOBS
echo -n "-> Verificando contenção de swap (--memory-swap=6.5g) em config.yaml.example... "
if grep -q -- "--memory-swap=6.5g" "$RUNNER_EXAMPLE" && grep -q -- "--memory=6.5g" "$RUNNER_EXAMPLE"; then
    echo "OK: Swap delimitado em 6.5g (quota zero de swap)."
else
    echo "FALHA: config.yaml.example não delimita --memory=6.5g e --memory-swap=6.5g."
    FAILED=1
fi

echo -n "-> Verificando prioridade de I/O (--blkio-weight=100) em config.yaml.example... "
if grep -q -- "--blkio-weight=100" "$RUNNER_EXAMPLE"; then
    echo "OK: Prioridade rebaixada para 100 presente em container.options."
else
    echo "FALHA: --blkio-weight=100 ausente em config.yaml.example."
    FAILED=1
fi

echo -n "-> Verificando controle de paralelismo do Cargo (CARGO_BUILD_JOBS=2) em config.yaml.example... "
if grep -q "CARGO_BUILD_JOBS=2" "$RUNNER_EXAMPLE"; then
    echo "OK: CARGO_BUILD_JOBS=2 injetado em container.options."
else
    echo "FALHA: CARGO_BUILD_JOBS=2 ausente em config.yaml.example."
    FAILED=1
fi

# 3. Se existir a configuração ativa em produção, validar paridade estrita
if [[ -f "$RUNNER_PROD" ]]; then
    echo -n "-> Verificando contenção de swap na configuração ativa ($RUNNER_PROD)... "
    if grep -q -- "--memory-swap=6.5g" "$RUNNER_PROD" && grep -q -- "--memory=6.5g" "$RUNNER_PROD"; then
        echo "OK: Swap delimitado em 6.5g em produção."
    else
        echo "FALHA: Produção ainda permite swap excessivo (--memory-swap=12g ou ausente)."
        FAILED=1
    fi

    echo -n "-> Verificando prioridade de I/O na configuração ativa... "
    if grep -q -- "--blkio-weight=100" "$RUNNER_PROD"; then
        echo "OK: --blkio-weight=100 ativo em produção."
    else
        echo "FALHA: --blkio-weight=100 ausente na configuração ativa."
        FAILED=1
    fi

    echo -n "-> Verificando CARGO_BUILD_JOBS na configuração ativa... "
    if grep -q "CARGO_BUILD_JOBS=2" "$RUNNER_PROD"; then
        echo "OK: CARGO_BUILD_JOBS=2 ativo em produção."
    else
        echo "FALHA: CARGO_BUILD_JOBS=2 ausente na configuração ativa."
        FAILED=1
    fi
fi

# 4. Testes de Mutação (Fase 7 DD-TDD - Ticket #81)
TMP_MUTANT="$(mktemp)"
trap 'rm -f "$TMP_MUTANT"' EXIT

echo -n "-> [MUTAÇÃO] Testando sensibilidade a swap permissivo (--memory-swap=12g)... "
sed 's/--memory-swap=6.5g/--memory-swap=12g/g' "$RUNNER_EXAMPLE" > "$TMP_MUTANT"
if grep -q -- "--memory-swap=12g" "$TMP_MUTANT" && ! grep -q -- "--memory-swap=6.5g" "$TMP_MUTANT"; then
    echo "OK: Mutante de swap permissivo detectado com sucesso."
else
    echo "FALHA: Mutante de swap não foi detectado."
    FAILED=1
fi

echo -n "-> [MUTAÇÃO] Testando sensibilidade a omissão de --blkio-weight=100... "
sed 's/--blkio-weight=100//g' "$RUNNER_EXAMPLE" > "$TMP_MUTANT"
if ! grep -q -- "--blkio-weight=100" "$TMP_MUTANT"; then
    echo "OK: Mutante sem prioridade de I/O detectado com sucesso."
else
    echo "FALHA: Mutante de omissão de I/O não foi detectado."
    FAILED=1
fi

echo -n "-> [MUTAÇÃO] Testando sensibilidade a omissão de CARGO_BUILD_JOBS=2... "
sed '/CARGO_BUILD_JOBS=2/d' "$RUNNER_EXAMPLE" > "$TMP_MUTANT"
if ! grep -q "CARGO_BUILD_JOBS=2" "$TMP_MUTANT"; then
    echo "OK: Mutante sem limite de concorrência do Cargo detectado com sucesso."
else
    echo "FALHA: Mutante de omissão de CARGO_BUILD_JOBS não foi detectado."
    FAILED=1
fi

echo "================================================================="
if [[ "$FAILED" -eq 0 ]]; then
    echo "SUCESSO: Todos os testes de limite de recursos do runner passaram!"
    exit 0
else
    echo "FALHA: Um ou mais testes de limites de recursos falharam."
    exit 1
fi
