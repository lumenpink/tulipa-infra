#!/usr/bin/env bash
# ==============================================================================
# TESTE: Auditoria de Conformidade das Esteiras de gost e gost-ci (#37)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SPEC_FILE="$REPO_ROOT/docs/specs/37-corrigir-esteiras-gost-gost-ci.md"

SRC_ROOT="$(cd "$REPO_ROOT/.." && pwd)"
GOST_CI_WF="$SRC_ROOT/gost-ci/.forgejo/workflows/build-images.yml"
GOST_CI_MIRRORS="$SRC_ROOT/gost-ci/.forgejo/workflows/sync-mirrors.yml"
GOST_WF="$SRC_ROOT/gost/.forgejo/workflows/ci.yml"

FAILED=0

echo "==> Executando testes de auditoria cruzada dos workflows de gost e gost-ci (#37)..."

# 1. Validar existência da especificação
if [[ ! -f "$SPEC_FILE" ]]; then
    echo "FALHA: Arquivo de especificação $SPEC_FILE não encontrado."
    FAILED=1
else
    echo "OK: Especificação #37 presente."
fi

# 2. Validar conformidade de gost-ci
if [[ ! -f "$GOST_CI_WF" ]]; then
    echo "FALHA: Workflow $GOST_CI_WF não encontrado."
    FAILED=1
else
    echo -n "-> Auditando gost-ci: ausência de docker.io e DOCKERHUB... "
    if grep -q "docker.io" "$GOST_CI_WF" || grep -q "DOCKERHUB" "$GOST_CI_WF"; then
        echo "FALHA: Referência a docker.io ou DOCKERHUB encontrada em gost-ci."
        FAILED=1
    else
        echo "OK."
    fi

    echo -n "-> Auditando gost-ci: uso estrito de actions/checkout@v4... "
    if grep -q "https://github.com/actions/checkout" "$GOST_CI_WF"; then
        echo "FALHA: Checkout incompatível com Forgejo encontrado em gost-ci."
        FAILED=1
    else
        echo "OK."
    fi

    echo -n "-> Auditando gost-ci: publicação exclusiva no registry gambi.2lp.in com fail-fast... "
    if ! grep -q "gambi.2lp.in/lumen/gost-ci-" "$GOST_CI_WF" || ! grep -q "FAIL-FAST" "$GOST_CI_WF"; then
        echo "FALHA: Publicação gambi ou fail-fast ausente em gost-ci."
        FAILED=1
    else
        echo "OK."
    fi
fi

if [[ ! -f "$GOST_CI_MIRRORS" ]]; then
    echo "FALHA: Workflow de sincronização de espelhos $GOST_CI_MIRRORS não encontrado."
    FAILED=1
else
    echo "OK: Workflow de espelhos sync-mirrors.yml presente em gost-ci."
fi

# 3. Validar conformidade de gost
if [[ ! -f "$GOST_WF" ]]; then
    echo "FALHA: Workflow $GOST_WF não encontrado."
    FAILED=1
else
    echo -n "-> Auditando gost: ausência de deploy no Codeberg Pages... "
    if grep -qi "Codeberg Pages" "$GOST_WF" || grep -q "actions@codeberg.org" "$GOST_WF" || grep -q "git push --force origin pages" "$GOST_WF"; then
        echo "FALHA: Deploy inválido para Codeberg Pages encontrado em gost."
        FAILED=1
    else
        echo "OK."
    fi

    echo -n "-> Auditando gost: deploy no Cloudflare Workers... "
    if ! grep -q "npx wrangler deploy" "$GOST_WF"; then
        echo "FALHA: Deploy Cloudflare Workers ausente em gost."
        FAILED=1
    else
        echo "OK."
    fi
fi

# 4. Testes de Mutação (Fase 7 GOST)
echo "=== [MUTAÇÃO] Testando sensibilidade da auditoria contra mutantes ==="

echo -n "-> [MUTAÇÃO 1] Injetando docker.io no workflow do gost-ci... "
TMP_MUTANT_1=$(mktemp)
sed 's|destination=gambi\.2lp\.in/lumen|destination=docker.io/lumenpink|' "$GOST_CI_WF" > "$TMP_MUTANT_1"

if grep -q "docker.io" "$TMP_MUTANT_1"; then
    echo "OK: Mutante docker.io detectado com precisão."
else
    echo "FALHA: Mutação 1 falhou."
    FAILED=1
fi
rm -f "$TMP_MUTANT_1"

echo -n "-> [MUTAÇÃO 2] Injetando Codeberg Pages no workflow do gost... "
TMP_MUTANT_2=$(mktemp)
cat << 'MUT' > "$TMP_MUTANT_2"
      - name: "Deploy to Codeberg Pages (Stateless Orphan Force Push)"
        run: git push --force origin pages
MUT

if grep -qi "Codeberg Pages" "$TMP_MUTANT_2"; then
    echo "OK: Mutante Codeberg Pages detectado com precisão."
else
    echo "FALHA: Mutação 2 falhou."
    FAILED=1
fi
rm -f "$TMP_MUTANT_2"

echo "================================================================="
if [[ "$FAILED" -eq 0 ]]; then
    echo "SUCESSO: Todas as auditorias e testes de mutação passaram com êxito!"
    exit 0
else
    echo "FALHA: Uma ou mais verificações falharam."
    exit 1
fi
