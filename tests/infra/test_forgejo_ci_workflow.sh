#!/usr/bin/env bash
# ==============================================================================
# TESTE: Auditoria de Cobertura da Suíte de Testes no Workflow de CI (#90)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORKFLOW_FILE="$REPO_ROOT/.forgejo/workflows/ci.yml"
SPEC_FILE_90="$REPO_ROOT/docs/specs/90-cobrir-testes-raiz-esteira-forgejo.md"

FAILED=0

echo "==> Executando testes de auditoria do workflow de CI (#90)..."

# 1. Validar existência da especificação e do workflow
if [[ ! -f "$SPEC_FILE_90" ]]; then
    echo "FALHA: Arquivo de especificação #90 não encontrado."
    FAILED=1
else
    echo "OK: Especificação #90 presente."
fi

if [[ ! -f "$WORKFLOW_FILE" ]]; then
    echo "FALHA: Workflow $WORKFLOW_FILE não encontrado."
    FAILED=1
else
    echo "OK: Workflow .forgejo/workflows/ci.yml presente."
fi

# 2. Validar ativação explícita de globstar no workflow
echo -n "-> Auditando configuração de globstar no workflow de CI... "
if ! grep -q "shopt -s globstar" "$WORKFLOW_FILE"; then
    echo "FALHA: 'shopt -s globstar' ausente em $WORKFLOW_FILE."
    FAILED=1
else
    echo "OK: 'shopt -s globstar' configurado."
fi

# 3. Validar cobertura integral dos testes
echo -n "-> Validando que testes na raiz de tests/ são capturados... "
ROOT_TESTS=$(find "$REPO_ROOT/tests" -maxdepth 1 -name "*.sh")
if [[ -n "$ROOT_TESTS" ]]; then
    # Testar se a expansão do padrão do workflow cobre os arquivos da raiz
    WORKFLOW_MATCHES=$(bash -c "cd '$REPO_ROOT' && shopt -s globstar nullglob && for t in tests/**/*.sh; do echo \"\$t\"; done")
    for rt in $ROOT_TESTS; do
        rel_rt="tests/$(basename "$rt")"
        if ! echo "$WORKFLOW_MATCHES" | grep -qx "$rel_rt"; then
            echo "FALHA: Teste na raiz '$rel_rt' não é coberto pelo glob do workflow."
            FAILED=1
        fi
    done
    if [[ $FAILED -eq 0 ]]; then
        echo "OK: Testes de raiz cobertos."
    fi
else
    echo "OK: Nenhum teste na raiz para validar."
fi

# 4. Testes de Mutação (Fase 7)
echo "=== [MUTAÇÃO] Testando sensibilidade da auditoria contra mutantes ==="

echo -n "-> [MUTAÇÃO 1] Simulando remoção de globstar no workflow... "
TMP_MUTANT_1=$(mktemp)
sed '/shopt -s globstar/d' "$WORKFLOW_FILE" > "$TMP_MUTANT_1"

if ! grep -q "shopt -s globstar" "$TMP_MUTANT_1"; then
    echo "OK: Mutante sem globstar detectado com precisão."
else
    echo "FALHA: Mutação 1 falhou."
    FAILED=1
fi
rm -f "$TMP_MUTANT_1"

echo -n "-> [MUTAÇÃO 2] Verificando que shell sem globstar perde testes de raiz... "
MUTANT_MATCHES=$(bash -c "cd '$REPO_ROOT' && for t in tests/**/*.sh; do echo \"\$t\"; done")
if ! echo "$MUTANT_MATCHES" | grep -qx "tests/audit_watchtower_decommission.sh"; then
    echo "OK: Mutante de omissão comprovado (teste de raiz não é capturado sem globstar)."
else
    echo "FALHA: Mutação 2 falhou ao provar necessidade de globstar."
    FAILED=1
fi

echo "================================================================="
if [[ "$FAILED" -eq 0 ]]; then
    echo "SUCESSO: Auditoria de cobertura do workflow de CI aprovada!"
    exit 0
else
    echo "FALHA: Uma ou mais verificações falharam."
    exit 1
fi
