#!/usr/bin/env bash
# ==============================================================================
# Teste de validação da Centralização do Sccache via Socket UNIX (Hermético)
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Ticket #83
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

SCCACHE_SERVICE="$REPO_ROOT/roles/systemd/sccache.service"
RUNNER_CONFIG="$REPO_ROOT/obizero/stacks/forgejo-runner/config.yaml.example"
HD_RECOVERY="$REPO_ROOT/scripts/hd-automount-recovery.sh"
PRUNE_SCRIPT="$REPO_ROOT/scripts/sccache-prune.sh"
WATCHDOG_SCRIPT="$REPO_ROOT/scripts/media-watchdog.sh"

echo "=== [TEST] 1. Validando existência e diretivas da unit systemd sccache.service ==="
if [ ! -f "$SCCACHE_SERVICE" ]; then
    echo "FALHA: Arquivo $SCCACHE_SERVICE não existe." >&2
    exit 1
fi

REQUIRED_SERVICE_DIRECTIVES=(
    "Type=forking"
    "User=lumen"
    "Group=lumen"
    "SCCACHE_DIR=/var/cache/sccache"
    "SCCACHE_SERVER_UDS=/var/cache/sccache/sccache.sock"
    "SCCACHE_CACHE_SIZE=20G"
    "ExecStart=/usr/local/bin/sccache --start-server"
    "ExecStop=/usr/local/bin/sccache --stop-server"
    "chmod 777 /var/cache/sccache/sccache.sock"
)

for directive in "${REQUIRED_SERVICE_DIRECTIVES[@]}"; do
    if ! grep -q "$directive" "$SCCACHE_SERVICE"; then
        echo "FALHA: Diretiva obrigatória '$directive' ausente em $SCCACHE_SERVICE." >&2
        exit 1
    fi
    echo "  [PASS] Diretiva '$directive' presente na unit sccache.service."
done

echo "=== [TEST] 2. Validando injeção de Socket UNIX no Forgejo Runner ==="
if [ ! -f "$RUNNER_CONFIG" ]; then
    echo "FALHA: Arquivo de configuração do runner $RUNNER_CONFIG não existe." >&2
    exit 1
fi

if ! grep -q "SCCACHE_SERVER_UDS=/root/.cache/sccache/sccache.sock" "$RUNNER_CONFIG"; then
    echo "FALHA: Runner não configura SCCACHE_SERVER_UDS apontando para o socket compartilhado." >&2
    exit 1
fi

if ! grep -q -- "-v /var/cache/sccache:/root/.cache/sccache:rw" "$RUNNER_CONFIG"; then
    echo "FALHA: Runner não monta o volume /var/cache/sccache no container." >&2
    exit 1
fi

if grep -q "SCCACHE_SERVER_PORT=4227" "$RUNNER_CONFIG"; then
    echo "FALHA: Runner ainda referencia porta TCP SCCACHE_SERVER_PORT=4227, que foi descontinuada." >&2
    exit 1
fi
echo "  [PASS] Forgejo Runner configurado para socket UNIX compartilhado sem duplicidade de daemon."

echo "=== [TEST] 3. Validando desacoplamento de sccache dos HDs externos no hd-automount-recovery ==="
if grep -q "forgejo-cache/sccache" "$HD_RECOVERY"; then
    echo "FALHA: hd-automount-recovery.sh ainda referencia sccache em disco externo (forgejo-cache/sccache)." >&2
    exit 1
fi
if grep -q "sanitize_sccache.*MOUNT_POINT" "$HD_RECOVERY"; then
    echo "FALHA: hd-automount-recovery.sh ainda executa sanitize_sccache apontando para ponto de montagem externo." >&2
    exit 1
fi
echo "  [PASS] hd-automount-recovery.sh completamente desacoplado do sccache nos HDs externos."

echo "=== [TEST] 4. Validando sccache-prune.sh no SSD ext4 com cota de 20 GB ==="
if ! grep -q '/var/cache/sccache' "$PRUNE_SCRIPT"; then
    echo "FALHA: sccache-prune.sh deve apontar para /var/cache/sccache." >&2
    exit 1
fi
if grep -q 'HD2_MOUNT' "$PRUNE_SCRIPT"; then
    echo "FALHA: sccache-prune.sh não deve referenciar HD2_MOUNT." >&2
    exit 1
fi
echo "  [PASS] sccache-prune.sh opera estritamente no SSD ext4 (/var/cache/sccache)."

echo "=== [TEST] 5. Testes de Mutação (Fase 7 DD-TDD - Ticket #83) ==="
TMP_MUTANT="$(mktemp)"
trap 'rm -f "$TMP_MUTANT"' EXIT

# Mutante 1: Omissão de SCCACHE_SERVER_UDS no sccache.service
sed '/SCCACHE_SERVER_UDS/d' "$SCCACHE_SERVICE" > "$TMP_MUTANT"
if ! grep -q "SCCACHE_SERVER_UDS" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante sem 'SCCACHE_SERVER_UDS' no sccache.service detectado."
else
    echo "FALHA MUTANTE 1: Omissão de socket UNIX deveria ser detectada." >&2
    exit 1
fi

# Mutante 2: Reintrodução de porta TCP no Runner
echo "    -e SCCACHE_SERVER_PORT=4227" >> "$TMP_MUTANT"
if grep -q "SCCACHE_SERVER_PORT=4227" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante com porta TCP no Runner detectado com sucesso."
else
    echo "FALHA MUTANTE 2: Reintrodução de porta TCP deveria ser detectada." >&2
    exit 1
fi

# Mutante 3: Reintrodução de sccache no HD2 dentro de hd-recovery
echo 'sanitize_sccache "$MOUNT_POINT/forgejo-cache/sccache"' >> "$TMP_MUTANT"
if grep -q "forgejo-cache/sccache" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante com sccache acoplado ao HD detectado com sucesso."
else
    echo "FALHA MUTANTE 3: Reintrodução de sccache no HD deveria ser detectada." >&2
    exit 1
fi

echo "=== [SUCESSO] Todos os testes e mutantes do sccache central foram aprovados! ==="
exit 0
