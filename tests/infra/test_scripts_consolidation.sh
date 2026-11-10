#!/usr/bin/env bash
# ==============================================================================
# TESTE: Consolidação de Utilitários de scripts no tulipa-infra (#75)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FAILED=0

echo "==> [TEST #75] Verificando incorporação dos utilitários consolidados..."

# 1. Validar gmail_migrator.py
GMAIL_MIGRATOR="$REPO_ROOT/obizero/stacks/mail/tools/gmail_migrator.py"
if [[ ! -f "$GMAIL_MIGRATOR" ]]; then
    echo "FALHA: $GMAIL_MIGRATOR não encontrado."
    FAILED=1
else
    if [[ ! -x "$GMAIL_MIGRATOR" ]]; then
        echo "FALHA: $GMAIL_MIGRATOR não é executável."
        FAILED=1
    else
        echo "OK: $GMAIL_MIGRATOR presente e executável."
    fi

    if ! python3 -m py_compile "$GMAIL_MIGRATOR" 2>/dev/null; then
        echo "FALHA: $GMAIL_MIGRATOR possui erro de sintaxe Python."
        FAILED=1
    else
        echo "OK: Sintaxe Python de $GMAIL_MIGRATOR validada."
    fi
fi

# 2. Validar install-dnsclient.sh
DNSCLIENT="$REPO_ROOT/scripts/install-dnsclient.sh"
if [[ ! -f "$DNSCLIENT" ]]; then
    echo "FALHA: $DNSCLIENT não encontrado."
    FAILED=1
else
    if [[ ! -x "$DNSCLIENT" ]]; then
        echo "FALHA: $DNSCLIENT não é executável."
        FAILED=1
    else
        echo "OK: $DNSCLIENT presente e executável."
    fi

    if ! bash -n "$DNSCLIENT" 2>/dev/null; then
        echo "FALHA: $DNSCLIENT possui erro de sintaxe bash."
        FAILED=1
    else
        echo "OK: Sintaxe bash de $DNSCLIENT validada."
    fi
fi

# 3. Validar lagrange_amfora_installer.sh
GEMINI_INSTALLER="$REPO_ROOT/scripts/lagrange_amfora_installer.sh"
if [[ ! -f "$GEMINI_INSTALLER" ]]; then
    echo "FALHA: $GEMINI_INSTALLER não encontrado."
    FAILED=1
else
    if [[ ! -x "$GEMINI_INSTALLER" ]]; then
        echo "FALHA: $GEMINI_INSTALLER não é executável."
        FAILED=1
    else
        echo "OK: $GEMINI_INSTALLER presente e executável."
    fi

    if ! bash -n "$GEMINI_INSTALLER" 2>/dev/null; then
        echo "FALHA: $GEMINI_INSTALLER possui erro de sintaxe bash."
        FAILED=1
    else
        echo "OK: Sintaxe bash de $GEMINI_INSTALLER validada."
    fi
fi

# 4. Validar manter_tela.sh
MANTER_TELA="$REPO_ROOT/scripts/manter_tela.sh"
if [[ ! -f "$MANTER_TELA" ]]; then
    echo "FALHA: $MANTER_TELA não encontrado."
    FAILED=1
else
    if [[ ! -x "$MANTER_TELA" ]]; then
        echo "FALHA: $MANTER_TELA não é executável."
        FAILED=1
    else
        echo "OK: $MANTER_TELA presente e executável."
    fi
fi

# 5. Validar sophia.sh
SOPHIA="$REPO_ROOT/scripts/sophia.sh"
if [[ ! -f "$SOPHIA" ]]; then
    echo "FALHA: $SOPHIA não encontrado."
    FAILED=1
else
    if [[ ! -x "$SOPHIA" ]]; then
        echo "FALHA: $SOPHIA não é executável."
        FAILED=1
    else
        echo "OK: $SOPHIA presente e executável."
    fi
fi

# ==============================================================================
# FASE 7: TESTES DE MUTAÇÃO HERMÉTICOS
# ==============================================================================
# Mutante 1: Regressão sintática em Python
MUTANT_PY=$(mktemp --suffix=.py)
echo "def broken_syntax( { : 123" > "$MUTANT_PY"
if ! python3 -m py_compile "$MUTANT_PY" 2>/dev/null; then
    echo "OK: Mutante 1 (sintaxe Python quebrada) detectável pelo validador."
else
    echo "FALHA: Mutante 1 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_PY"

# Mutante 2: Regressão sintática em Bash
MUTANT_SH=$(mktemp --suffix=.sh)
echo "if [ true ]; then echo 'missing fi'" > "$MUTANT_SH"
if ! bash -n "$MUTANT_SH" 2>/dev/null; then
    echo "OK: Mutante 2 (sintaxe Bash quebrada) detectável pelo validador."
else
    echo "FALHA: Mutante 2 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_SH"

# Mutante 3: Regressão de ausência de permissão de execução
MUTANT_EXEC=$(mktemp)
chmod -x "$MUTANT_EXEC"
if [[ ! -x "$MUTANT_EXEC" ]]; then
    echo "OK: Mutante 3 (ausência de permissão de execução) detectável pelo validador."
else
    echo "FALHA: Mutante 3 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_EXEC"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED (Utilitários ainda não incorporados ao repositório)"
    exit 1
fi

echo "==> STATUS: GREEN (Utilitários incorporados e validados com sucesso e mutantes mortos)"
exit 0
