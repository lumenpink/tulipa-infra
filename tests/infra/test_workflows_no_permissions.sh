#!/bin/bash
set -eo pipefail

echo "=== [TEST] Auditoria Global de ausência de permissions no ecossistema (baquara-infra) ==="

check_file_permissions() {
    local file="$1"
    if grep -nE '^[[:space:]]*permissions:' "$file"; then
        return 1
    fi
    return 0
}

FAILED=0
AUDITED=0

for repo in /home/lumen/src/*; do
    [ -d "$repo/.git" ] || continue
    wf_dir="$repo/.forgejo/workflows"
    [ -d "$wf_dir" ] || continue

    repo_name=$(basename "$repo")
    for wf in "$wf_dir"/*.yml "$wf_dir"/*.yaml; do
        [ -f "$wf" ] || continue
        AUDITED=$((AUDITED + 1))
        if ! check_file_permissions "$wf"; then
            echo "  [FAIL] $repo_name: $(basename "$wf") contém 'permissions:' incompatível"
            FAILED=1
        fi
    done
done

echo "  -> Workflows auditados no ecossistema: $AUDITED"

if [ $FAILED -ne 0 ]; then
    echo "❌ [FAIL] Diretivas 'permissions:' ainda detectadas no ecossistema."
    exit 1
fi

echo "=== [MUTATION] Testes de Mutação (Sensibilidade a permissions) ==="
TMP_MUTANT=$(mktemp --suffix=.yml)
trap 'rm -f "$TMP_MUTANT"' EXIT

cat << 'EOF' > "$TMP_MUTANT"
name: Mutante Top
on: push
permissions:
  contents: write
jobs:
  test:
    runs-on: ubuntu-latest
EOF

if check_file_permissions "$TMP_MUTANT" >/dev/null 2>&1; then
    echo "  [FAIL] Mutante 1 não foi detectado!"
    exit 1
else
    echo "  [PASS] Mutante 1 (permissions no topo) detectado com sucesso"
fi

cat << 'EOF' > "$TMP_MUTANT"
name: Mutante Job
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    permissions:
      contents: read
EOF

if check_file_permissions "$TMP_MUTANT" >/dev/null 2>&1; then
    echo "  [FAIL] Mutante 2 não foi detectado!"
    exit 1
else
    echo "  [PASS] Mutante 2 (permissions em job) detectado com sucesso"
fi

echo "✔ [PASS] Todos os $AUDITED workflows do ecossistema e mutantes estão 100% em conformidade!"
