#!/usr/bin/env bash
# ==============================================================================
# TESTE: Persistência de Cache do Rust (Cargo no HD2 / sccache no SSD) (#35, #65, #69, #70)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RUNNER_COMPOSE="$REPO_ROOT/obizero/stacks/forgejo-runner/compose.yaml"
RUNNER_CONFIG="$REPO_ROOT/obizero/stacks/forgejo-runner/config.yaml.example"
RUNNER_SPEC="$REPO_ROOT/docs/specs/70-migrar-sccache-para-ssd-ext4-com-teto-de-20g.md"

FAILED=0

echo "==> Executando testes de persistência de cache do Rust (Cargo HD2 / sccache SSD) para o Forgejo Runner..."

# 1. Validar existência dos arquivos de configuração e especificação
if [[ ! -f "$RUNNER_SPEC" ]]; then
    echo "FALHA: Arquivo de especificação $RUNNER_SPEC não encontrado."
    FAILED=1
fi

if [[ ! -f "$RUNNER_COMPOSE" ]]; then
    echo "FALHA: Arquivo $RUNNER_COMPOSE não encontrado."
    FAILED=1
fi

if [[ ! -f "$RUNNER_CONFIG" ]]; then
    echo "FALHA: Arquivo $RUNNER_CONFIG não encontrado."
    FAILED=1
fi

# 2. Validar compose.yml: mount de cache em /media/hd2 com create_host_path: false
echo -n "-> Verificando proteção de montagem do HD2 no compose.yml... "
if grep -q "/media/hd2/forgejo-cache/actions" "$RUNNER_COMPOSE" && \
   grep -q "create_host_path:\s*false" "$RUNNER_COMPOSE"; then
    echo "OK: Cache de actions em /media/hd2 com create_host_path: false."
else
    echo "FALHA: compose.yml não monta /media/hd2/forgejo-cache/actions com create_host_path: false."
    FAILED=1
fi

# 3. Validar config.yaml.example: mounts de Cargo registry, git e sccache
echo -n "-> Verificando montagens de Cargo registry e git em container.options... "
if grep -q "/media/hd2/forgejo-cache/cargo/registry:/root/\.cargo/registry:rw" "$RUNNER_CONFIG" && \
   grep -q "/media/hd2/forgejo-cache/cargo/git:/root/\.cargo/git:rw" "$RUNNER_CONFIG"; then
    echo "OK: Volumes de Cargo registry e git declarados em container.options."
else
    echo "FALHA: Volumes de Cargo registry e git ausentes ou incorretos em container.options."
    FAILED=1
fi

echo -n "-> Verificando cache de compilação sccache no SSD em container.options... "
if grep -q "/var/cache/sccache:/root/\.cache/sccache:rw" "$RUNNER_CONFIG" && \
   grep -q "SCCACHE_DIR=/root/\.cache/sccache" "$RUNNER_CONFIG" && \
   grep -q "SCCACHE_CACHE_SIZE=20G" "$RUNNER_CONFIG"; then
    echo "OK: sccache declarado no SSD com SCCACHE_DIR e teto de 20G em container.options."
else
    echo "FALHA: sccache ausente, fora do SSD ou sem teto de 20G em container.options."
    FAILED=1
fi

# 4. Validar container.valid_volumes para autorização estrita
echo -n "-> Verificando autorização estrita em container.valid_volumes... "
if grep -q -- "- /media/hd2/forgejo-cache/cargo/registry" "$RUNNER_CONFIG" && \
   grep -q -- "- /media/hd2/forgejo-cache/cargo/git" "$RUNNER_CONFIG" && \
   grep -q -- "- /var/cache/sccache" "$RUNNER_CONFIG"; then
    echo "OK: Todos os volumes de cache devidamente autorizados em valid_volumes."
else
    echo "FALHA: Volumes de cache ausentes em valid_volumes de config.yaml.example."
    FAILED=1
fi

# 5. [MUTAÇÃO] Testar rejeição de montagem sobrepondo /root/.cargo inteiro
echo -n "-> [MUTAÇÃO] Verificando proteção contra sobreposição destrutiva de /root/.cargo... "
if grep -qE "[\"'\s]-v\s+/media/hd[12]/[^:]+:/root/\.cargo:rw" "$RUNNER_CONFIG"; then
    echo "FALHA: Detectada montagem perigosa que sobrepõe /root/.cargo/bin."
    FAILED=1
else
    echo "OK: /root/.cargo/bin protegido contra sobreposição."
fi

# 6. [MUTAÇÃO] Testar rejeição de omissão de create_host_path: false
echo -n "-> [MUTAÇÃO] Testando sensibilidade a create_host_path permissivo... "
TMP_MUTATION=$(mktemp)
sed 's/create_host_path:\s*false/create_host_path: true/' "$RUNNER_COMPOSE" > "$TMP_MUTATION"
if grep -q "/media/hd2" "$TMP_MUTATION" && ! grep -q "create_host_path:\s*false" "$TMP_MUTATION"; then
    echo "OK: Mutação detectada com precisão."
else
    echo "FALHA: Mutação não isolou falha."
    FAILED=1
fi
rm -f "$TMP_MUTATION"

# 7. [MUTAÇÃO] Testar rejeição de teto incorreto ou retorno do sccache para HD2
echo -n "-> [MUTAÇÃO] Testando sensibilidade à regressão de sccache no HD2... "
TMP_MUTATION_SCCACHE=$(mktemp)
sed 's|/var/cache/sccache|/media/hd2/forgejo-cache/sccache|g' "$RUNNER_CONFIG" > "$TMP_MUTATION_SCCACHE"
if ! grep -q "/var/cache/sccache:/root/\.cache/sccache:rw" "$TMP_MUTATION_SCCACHE"; then
    echo "OK: Mutação de regressão de path detectada com sucesso."
else
    echo "FALHA: Mutação de path não foi detectada."
    FAILED=1
fi
rm -f "$TMP_MUTATION_SCCACHE"

echo "================================================================="
if [[ "$FAILED" -eq 0 ]]; then
    echo "SUCESSO: Todos os testes de persistência de cache do Rust no HD2 passaram!"
    exit 0
else
    echo "FALHA: Um ou mais testes de infraestrutura falharam."
    exit 1
fi
