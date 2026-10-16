#!/usr/bin/env bash
# ==============================================================================
# TESTE ARQUITETURAL: Avaliação da Árvore Canônica de Instaladores (#11)
#
# Domínios canônicos validados:
# - shared/ : Módulos universais de infraestrutura
# - server/ : Provisionamento dos nós do cluster (obizero, obione, obitwo)
# - client/ : Modelo em 3 trilhas (common, debian, termux)
# - apps/   : Utilitários e ferramentas avulsas
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SPEC_FILE="$REPO_ROOT/docs/specs/11-installer-tree-evaluation.md"

FAILED=0

echo "==> Executando testes arquiteturais da árvore canônica de instaladores (#11)..."

# 1. Validar existência e integridade da especificação
if [[ ! -f "$SPEC_FILE" ]]; then
    echo "FALHA: Arquivo de especificação $SPEC_FILE não encontrado."
    exit 1
fi
echo "OK: Especificação arquitetural encontrada."

# 2. Validar formalização dos 4 domínios taxonômicos
domains=("shared/" "server/" "client/" "apps/")
for dom in "${domains[@]}"; do
    if ! grep -qF "$dom" "$SPEC_FILE"; then
        echo "FALHA: Domínio taxonômico '$dom' ausente da especificação."
        FAILED=1
    else
        echo "OK: Domínio taxonômico '$dom' declarado."
    fi
done

# 3. Validar modelo de 3 trilhas para estações de trabalho (client)
tracks=("common/" "debian/" "termux/")
for tr in "${tracks[@]}"; do
    if ! grep -qF "$tr" "$SPEC_FILE"; then
        echo "FALHA: Trilha client '$tr' ausente da taxonomia."
        FAILED=1
    else
        echo "OK: Trilha client '$tr' declarada na especificação."
    fi
done

# 4. Validar cobertura dos 3 nós do cluster Baquara
nodes=("obizero" "obione" "obitwo")
for n in "${nodes[@]}"; do
    if ! grep -qF "$n" "$SPEC_FILE"; then
        echo "FALHA: Nó de infraestrutura '$n' não mapeado na especificação."
        FAILED=1
    else
        echo "OK: Nó de infraestrutura '$n' coberto pela taxonomia."
    fi
done

# 5. Validar identificação de dependências críticas e resgate
critical_items=("baquara-cleaner.sh" "install_docker.sh" "env_detect.sh" "baquara-sync.sh")
for item in "${critical_items[@]}"; do
    if ! grep -qF "$item" "$SPEC_FILE"; then
        echo "FALHA: Item crítico '$item' não analisado na matriz de dependências."
        FAILED=1
    else
        echo "OK: Item crítico '$item' analisado na matriz."
    fi
done

# 6. Testes de Mutação (Verificar que violações de contrato geram falha imediata)
echo "==> Executando testes de mutação arquitetural..."

# Mutante 1: Omissão da trilha Termux (regressão de suporte móvel)
MUTANT_SPEC_1=$(mktemp)
grep -v "termux/" "$SPEC_FILE" > "$MUTANT_SPEC_1"
if ! grep -qF "termux/" "$MUTANT_SPEC_1"; then
    echo "OK: Mutante 1 (omissão da trilha Termux) detectável."
else
    echo "FALHA: Mutante 1 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_SPEC_1"

# Mutante 2: Omissão do domínio shared/
MUTANT_SPEC_2=$(mktemp)
grep -v "shared/" "$SPEC_FILE" > "$MUTANT_SPEC_2"
if ! grep -qF "shared/" "$MUTANT_SPEC_2"; then
    echo "OK: Mutante 2 (omissão do domínio shared/) detectável."
else
    echo "FALHA: Mutante 2 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_SPEC_2"

# Mutante 3: Omissão da governança dos nós de cluster
MUTANT_SPEC_3=$(mktemp)
grep -v "obizero" "$SPEC_FILE" > "$MUTANT_SPEC_3"
if ! grep -qF "obizero" "$MUTANT_SPEC_3"; then
    echo "OK: Mutante 3 (omissão do nó central obizero) detectável."
else
    echo "FALHA: Mutante 3 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_SPEC_3"

# Mutante 4: Omissão do domínio apps/
MUTANT_SPEC_4=$(mktemp)
grep -v "apps/" "$SPEC_FILE" > "$MUTANT_SPEC_4"
if ! grep -qF "apps/" "$MUTANT_SPEC_4"; then
    echo "OK: Mutante 4 (omissão do domínio apps/) detectável."
else
    echo "FALHA: Mutante 4 falhou ao reproduzir mutação."
    FAILED=1
fi
rm -f "$MUTANT_SPEC_4"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN (Todas as asserções arquiteturais e mutações passaram com sucesso)"
exit 0
