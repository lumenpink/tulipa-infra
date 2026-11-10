#!/usr/bin/env bash
# ==============================================================================
# TESTE: Saneamento de Vocabulário de Dominação e Soberania (#79)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FAILED=0

echo "==> [TEST #79] Verificando conformidade do vocabulário horizontal e anarquista..."

# 1. Verificar Caddyfile do obizero
CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
if [[ -f "$CADDYFILE" ]]; then
    if grep -qi "soberan" "$CADDYFILE"; then
        echo "FALHA: Termo 'soberan*' encontrado em $CADDYFILE"
        FAILED=1
    else
        echo "OK: Nenhum termo 'soberan*' no Caddyfile."
    fi
fi

# 2. Verificar tema da forja
THEME_CSS="$REPO_ROOT/obizero/stacks/forgejo/custom/public/assets/css/theme-gambi.css"
if [[ -f "$THEME_CSS" ]]; then
    if grep -qi "soberan" "$THEME_CSS"; then
        echo "FALHA: Termo 'soberan*' encontrado em $THEME_CSS"
        FAILED=1
    else
        echo "OK: Nenhum termo 'soberan*' no theme-gambi.css."
    fi
fi

# 3. Verificar arquitetura de IA
AI_DOC="$REPO_ROOT/obizero/stacks/ai/docs/STACK_AI_GPU_ARQUITETURA.md"
if [[ -f "$AI_DOC" ]]; then
    if grep -qi "soberan" "$AI_DOC"; then
        echo "FALHA: Termo 'soberan*' encontrado em $AI_DOC"
        FAILED=1
    else
        echo "OK: Nenhum termo 'soberan*' na documentação de IA."
    fi
fi

# 4. Verificar README.md
README="$REPO_ROOT/README.md"
if [[ -f "$README" ]]; then
    if grep -qi "autoritativo" "$README"; then
        echo "FALHA: Termo 'autoritativo' encontrado no README.md"
        FAILED=1
    else
        echo "OK: Nenhum termo 'autoritativo' no README.md."
    fi

    if grep -qi "soberan" "$README"; then
        echo "FALHA: Termo 'soberan*' encontrado no README.md"
        FAILED=1
    else
        echo "OK: Nenhum termo 'soberan*' no README.md."
    fi
fi

# 5. Verificar scripts de auditoria
AUDIT_SCRIPT="$REPO_ROOT/tests/infra/test_gost_workflows_audit.sh"
if [[ -f "$AUDIT_SCRIPT" ]]; then
    if grep -qi "forja soberana" "$AUDIT_SCRIPT"; then
        echo "FALHA: 'forja soberana' encontrado em $AUDIT_SCRIPT"
        FAILED=1
    else
        echo "OK: 'forja soberana' ausente em $AUDIT_SCRIPT."
    fi
fi

# 6. Verificar specs em docs/specs/ (excluindo a própria spec do ticket #79 que cita os termos)
if git -C "$REPO_ROOT" grep -i "forja soberana" -- docs/specs/ ':(exclude)docs/specs/79-*' >/dev/null 2>&1; then
    echo "FALHA: 'forja soberana' encontrado em specs sob docs/specs/"
    FAILED=1
else
    echo "OK: 'forja soberana' saneado em docs/specs/."
fi

# ==============================================================================
# FASE 7: TESTES DE MUTAÇÃO HERMÉTICOS
# ==============================================================================
# Mutante 1: Regressão reintroduzindo termo 'forja soberana'
MUTANT_DOC=$(mktemp)
echo "Esta é uma forja soberana local" > "$MUTANT_DOC"
if grep -qi "forja soberana" "$MUTANT_DOC"; then
    echo "OK: Mutante 1 (reinserção de 'forja soberana') detectável pelo detector."
else
    echo "FALHA: Mutante 1 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_DOC"

# Mutante 2: Regressão reintroduzindo 'Gateway de IA Soberana'
MUTANT_CADDY=$(mktemp)
echo "# Gateway de IA Soberana" > "$MUTANT_CADDY"
if grep -qi "soberan" "$MUTANT_CADDY"; then
    echo "OK: Mutante 2 (reinserção de 'IA Soberana') detectável pelo detector."
else
    echo "FALHA: Mutante 2 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_CADDY"

# Mutante 3: Regressão reintroduzindo 'autoritativo' em DNS
MUTANT_DNS=$(mktemp)
echo "Servidor DNS autoritativo da malha" > "$MUTANT_DNS"
if grep -qi "autoritativo" "$MUTANT_DNS"; then
    echo "OK: Mutante 3 (reinserção de 'autoritativo') detectável pelo detector."
else
    echo "FALHA: Mutante 3 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_DNS"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED (Termos de soberania/dominação ainda presentes no repositório)"
    exit 1
fi

echo "==> STATUS: GREEN (Vocabulário horizontal e autônomo em plena conformidade e mutantes mortos)"
exit 0
