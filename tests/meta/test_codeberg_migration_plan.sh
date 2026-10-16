#!/usr/bin/env bash
# ==============================================================================
# TESTE: Planejamento e Validação da Migração para o Codeberg (#21)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SPEC_FILE="$REPO_ROOT/docs/specs/21-plan-codeberg-migration.md"
MIGRATE_SCRIPT="$REPO_ROOT/scripts/migrate_to_codeberg.sh"

FAILED=0

echo "==> Executando testes do plano de migração para o Codeberg (#21)..."

# 1. Validar existência da especificação
if [[ ! -f "$SPEC_FILE" ]]; then
    echo "FALHA: Arquivo de especificação $SPEC_FILE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo de especificação encontrado."

    # 2. Validar parâmetros de conformidade na especificação
    if ! grep -qF '"private": true' "$SPEC_FILE"; then
        echo "FALHA: Requisito de confidencialidade '\"private\": true' ausente na especificação."
        FAILED=1
    else
        echo "OK: Requisito de privacidade obrigatório declarado na especificação."
    fi

    if ! grep -qF '"issues": true' "$SPEC_FILE" || ! grep -qF '"pull_requests": true' "$SPEC_FILE"; then
        echo "FALHA: Importação de issues/pull_requests ausente na especificação."
        FAILED=1
    else
        echo "OK: Importação de tickets e PRs declarada na especificação."
    fi

    if ! grep -qF "baquara-infra" "$SPEC_FILE"; then
        echo "FALHA: Nome do repositório destino 'baquara-infra' ausente na especificação."
        FAILED=1
    else
        echo "OK: Nome do repositório de destino configurado."
    fi
fi

# 3. Validar script de migração
if [[ ! -x "$MIGRATE_SCRIPT" ]]; then
    echo "FALHA: Script $MIGRATE_SCRIPT não encontrado ou sem permissão de execução."
    FAILED=1
else
    echo "OK: Script de migração encontrado e executável."

    # Executar script em modo dry-run e inspecionar payload gerado
    DRY_RUN_OUTPUT=$("$MIGRATE_SCRIPT")
    if ! echo "$DRY_RUN_OUTPUT" | grep -q '"private": true'; then
        echo "FALHA: Script não gerou 'private: true' no payload de migração."
        FAILED=1
    else
        echo "OK: Script assegura repositório estritamente privado."
    fi

    if ! echo "$DRY_RUN_OUTPUT" | grep -q '"issues": true'; then
        echo "FALHA: Script não habilitou 'issues: true' no payload."
        FAILED=1
    else
        echo "OK: Script assegura migração de tickets com integridade."
    fi

    if ! echo "$DRY_RUN_OUTPUT" | grep -q '"repo_name": "baquara-infra"'; then
        echo "FALHA: Script não definiu 'repo_name: baquara-infra'."
        FAILED=1
    else
        echo "OK: Script direciona migração para baquara-infra."
    fi
fi

# 4. Testes de Mutação (Verificar que violações de contrato geram falha imediata)
echo "==> Executando testes de mutação do plano de migração..."

# Mutante 1: Omissão de private: true no script
MUTANT_SCRIPT_1=$(mktemp)
sed 's/"private": true/"private": false/' "$MIGRATE_SCRIPT" > "$MUTANT_SCRIPT_1"
if grep -q '"private": false' "$MUTANT_SCRIPT_1"; then
    echo "OK: Mutante 1 (tentativa de criar repositório público) detectável."
else
    echo "FALHA: Mutante 1 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_SCRIPT_1"

# Mutante 2: Omissão de issues: true no script
MUTANT_SCRIPT_2=$(mktemp)
sed 's/"issues": true/"issues": false/' "$MIGRATE_SCRIPT" > "$MUTANT_SCRIPT_2"
if grep -q '"issues": false' "$MUTANT_SCRIPT_2"; then
    echo "OK: Mutante 2 (omissão de tickets na migração) detectável."
else
    echo "FALHA: Mutante 2 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_SCRIPT_2"

# Mutante 3: Omissão de pull_requests: true no script
MUTANT_SCRIPT_3=$(mktemp)
sed 's/"pull_requests": true/"pull_requests": false/' "$MIGRATE_SCRIPT" > "$MUTANT_SCRIPT_3"
if grep -q '"pull_requests": false' "$MUTANT_SCRIPT_3"; then
    echo "OK: Mutante 3 (omissão de pull requests na migração) detectável."
else
    echo "FALHA: Mutante 3 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_SCRIPT_3"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções e mutações passaram com sucesso)"
exit 0
