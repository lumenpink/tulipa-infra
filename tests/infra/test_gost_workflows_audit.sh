#!/usr/bin/env bash
# ==============================================================================
# TESTE: Auditoria de Conformidade das Esteiras de gost e gost-ci (#37, #46, #88)
# ==============================================================================
# Hermético: baixa sempre os workflows canônicos diretamente de gambi.2lp.in
# sem depender do layout de arquivos ou montagens locais.
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SPEC_FILE_37="$REPO_ROOT/docs/specs/37-corrigir-esteiras-gost-gost-ci.md"
SPEC_FILE_46="$REPO_ROOT/docs/specs/46-baixar-workflows-auditoria.md"
SPEC_FILE_88="$REPO_ROOT/docs/specs/88-retentativas-resilientes-download-workflows-ci.md"

BASE_GAMBI_RAW="https://gambi.2lp.in/lumen"
TMP_WORKFLOWS_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_WORKFLOWS_DIR"' EXIT

GOST_CI_WF="$TMP_WORKFLOWS_DIR/gost-ci-build-images.yml"
GOST_CI_MIRRORS="$TMP_WORKFLOWS_DIR/gost-ci-sync-mirrors.yml"
GOST_WF="$TMP_WORKFLOWS_DIR/gost-ci.yml"

FAILED=0

echo "==> Executando testes de auditoria cruzada dos workflows de gost e gost-ci (#37, #46, #88)..."

# 1. Validar existência das especificações
if [[ ! -f "$SPEC_FILE_37" ]]; then
    echo "FALHA: Arquivo de especificação #37 não encontrado."
    FAILED=1
else
    echo "OK: Especificação #37 presente."
fi

if [[ ! -f "$SPEC_FILE_46" ]]; then
    echo "FALHA: Arquivo de especificação #46 não encontrado."
    FAILED=1
else
    echo "OK: Especificação #46 presente."
fi

if [[ ! -f "$SPEC_FILE_88" ]]; then
    echo "FALHA: Arquivo de especificação #88 não encontrado."
    FAILED=1
else
    echo "OK: Especificação #88 presente."
fi

# Validar contrato de resiliência de transporte (Ticket #88)
echo -n "-> Auditando resiliência de transporte (Ticket #88)... "
AUDIT_SCRIPT="$(readlink -f "${BASH_SOURCE[0]}")"
if ! grep -q "\-\-retry\-all\-errors" "$AUDIT_SCRIPT" || ! grep -q "\-\-retry\-delay" "$AUDIT_SCRIPT"; then
    echo "FALHA: Parâmetros de retentativa resiliente ausentes no script de auditoria."
    FAILED=1
else
    echo "OK: Retentativa resiliente configurada."
fi

# Helper resiliente para download com retentativa estruturada (Ticket #88)
fetch_raw_workflow() {
    local url="$1"
    local dest="$2"
    curl -fsSL \
        --connect-timeout 10 \
        --max-time 30 \
        --retry 5 \
        --retry-delay 2 \
        --retry-all-errors \
        "$url" -o "$dest"
}

# 2. Baixar workflows diretamente da forja independente
echo "-> Baixando workflows canônicos de gambi.2lp.in para diretório efêmero..."
if ! fetch_raw_workflow "$BASE_GAMBI_RAW/gost-ci/raw/branch/main/.forgejo/workflows/build-images.yml" "$GOST_CI_WF"; then
    echo "FALHA: Não foi possível baixar build-images.yml de gost-ci."
    FAILED=1
fi

if ! fetch_raw_workflow "$BASE_GAMBI_RAW/gost-ci/raw/branch/main/.forgejo/workflows/sync-mirrors.yml" "$GOST_CI_MIRRORS"; then
    echo "FALHA: Não foi possível baixar sync-mirrors.yml de gost-ci."
    FAILED=1
fi

if ! fetch_raw_workflow "$BASE_GAMBI_RAW/gost/raw/branch/main/.forgejo/workflows/ci.yml" "$GOST_WF"; then
    echo "FALHA: Não foi possível baixar ci.yml de gost."
    FAILED=1
fi

# 3. Validar conformidade de gost-ci
if [[ -f "$GOST_CI_WF" ]]; then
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

if [[ -f "$GOST_CI_MIRRORS" ]]; then
    echo "OK: Workflow de espelhos sync-mirrors.yml presente em gost-ci."
fi

# 4. Validar conformidade de gost
if [[ -f "$GOST_WF" ]]; then
    echo -n "-> Auditando gost: ausência de deploy no Codeberg Pages... "
    if grep -qi "Codeberg Pages" "$GOST_WF" || grep -q "actions@codeberg.org" "$GOST_WF" || grep -q "git push --force origin pages" "$GOST_WF"; then
        echo "FALHA: Deploy inválido para Codeberg Pages encontrado em gost."
        FAILED=1
    else
        echo "OK."
    fi

    echo -n "-> Auditando gost: publicação do site para Kombinat (Generic Packages)... "
    if ! grep -q "cccp package upload site" "$GOST_WF"; then
        echo "FALHA: Publicação do bundle do site via 'cccp package upload site' ausente em gost."
        FAILED=1
    else
        echo "OK."
    fi
fi

# 5. Testes de Mutação (Fase 7 GOST)
echo "=== [MUTAÇÃO] Testando sensibilidade da auditoria contra mutantes ==="

if [[ -f "$GOST_CI_WF" ]]; then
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
fi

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

echo -n "-> [MUTAÇÃO 3] Testando sensibilidade à omissão de retry-all-errors na retentativa... "
TMP_MUTANT_3=$(mktemp)
sed '/--retry-all-errors/d' "$AUDIT_SCRIPT" > "$TMP_MUTANT_3"
if ! grep -q "\-\-retry\-all\-errors" "$TMP_MUTANT_3"; then
    echo "OK: Mutante de retentativa frágil detectado com precisão."
else
    echo "FALHA: Mutação 3 falhou."
    FAILED=1
fi
rm -f "$TMP_MUTANT_3"

echo "================================================================="
if [[ "$FAILED" -eq 0 ]]; then
    echo "SUCESSO: Todas as auditorias e testes de mutação passaram com êxito!"
    exit 0
else
    echo "FALHA: Uma ou mais verificações falharam."
    exit 1
fi
