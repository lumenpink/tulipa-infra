#!/usr/bin/env bash
# ==============================================================================
# Teste de validação da rotina de Automount & Recovery de HDs (Hermético)
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Ticket #51
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
RECOVERY_SCRIPT="${RECOVERY_SCRIPT:-$REPO_ROOT/scripts/hd-automount-recovery.sh}"

echo "=== [TEST] 1. Validando existência e permissão de execução do script canônico ==="
if [ ! -f "$RECOVERY_SCRIPT" ]; then
    echo "FALHA: Script canônico $RECOVERY_SCRIPT não existe no repositório." >&2
    exit 1
fi

if [ ! -x "$RECOVERY_SCRIPT" ]; then
    echo "FALHA: Script $RECOVERY_SCRIPT não possui permissão de execução (+x)." >&2
    exit 1
fi

echo "=== [TEST] 2. Validando sintaxe do interpretador Bash ==="
if ! bash -n "$RECOVERY_SCRIPT"; then
    echo "FALHA: Erro de sintaxe detectado em $RECOVERY_SCRIPT." >&2
    exit 1
fi

echo "=== [TEST] 3. Validando presença de rotinas essenciais de resiliência ==="
REQUIRED_FUNCTIONS=(
    "clean_runner_tasks"
    "clean_mount_zombies"
    "check_and_repair_ntfs"
    "sanitize_sccache"
    "recover_forgejo_jobs"
)

for fn in "${REQUIRED_FUNCTIONS[@]}"; do
    if ! grep -q "^${fn}()" "$RECOVERY_SCRIPT" && ! grep -q "${fn}()" "$RECOVERY_SCRIPT"; then
        echo "FALHA: Função obrigatória '${fn}' não declarada no script." >&2
        exit 1
    fi
    echo "  [PASS] Função '${fn}' presente."
done

echo "=== [TEST] 4. Validando regras de isolamento de partição raiz (100% no HD) ==="
# Não deve apontar diretórios de cache para /var/cache/forgejo-runner ou caminhos no SSD raiz
if grep -q "/var/cache/forgejo-runner" "$RECOVERY_SCRIPT"; then
    echo "FALHA: O script referenciou /var/cache no disco raiz, violando a regra de 100% no HD." >&2
    exit 1
fi

echo "=== [TEST] 4.1 Validando política mandatória '--pull never' no hd-automount-recovery ==="
while IFS= read -r line; do
    if ! echo "$line" | grep -q -- "--pull never"; then
        echo "FALHA: Invocação de docker compose up sem '--pull never' encontrada: $line" >&2
        exit 1
    fi
done < <(grep "docker compose" "$RECOVERY_SCRIPT" | grep " up ")
echo "  [PASS] Todos os 'docker compose up' executam estritamente com '--pull never'."

echo "=== [TEST] 4.2 Validando desacoplamento de responsabilidades entre HD1 e HD2 (#65) ==="
# Extrair blocos específicos de cada disco para análise isolada
HD1_SECTION=$(sed -n '/TARGET_UUID.*9830CEF930CEDCFE/,/TARGET_UUID.*644808284807F796/p' "$RECOVERY_SCRIPT")
HD2_SECTION=$(sed -n '/TARGET_UUID.*644808284807F796/,/^[[:space:]]*fi[[:space:]]*$/p' "$RECOVERY_SCRIPT")

# 1. HD1 NÃO deve gerenciar Forgejo nem Runner nem acionar recover_forgejo_jobs
if echo "$HD1_SECTION" | grep -q "FORGEJO_COMPOSE"; then
    echo "FALHA: HD1 ainda referencia FORGEJO_COMPOSE. A Forgejo deve residir exclusivamente no HD2." >&2
    exit 1
fi
if echo "$HD1_SECTION" | grep -q "RUNNER_COMPOSE"; then
    echo "FALHA: HD1 ainda referencia RUNNER_COMPOSE. O Runner deve residir exclusivamente no HD2." >&2
    exit 1
fi
if echo "$HD1_SECTION" | grep -q "recover_forgejo_jobs"; then
    echo "FALHA: HD1 ainda aciona recover_forgejo_jobs. Deve residir exclusivamente no HD2." >&2
    exit 1
fi

# 2. HD2 DEVE gerenciar Forgejo, Runner, Infra Caches, sanitize_sccache e recover_forgejo_jobs
if ! echo "$HD2_SECTION" | grep -q "FORGEJO_COMPOSE"; then
    echo "FALHA: HD2 não referencia FORGEJO_COMPOSE no ciclo de recuperação." >&2
    exit 1
fi
if ! echo "$HD2_SECTION" | grep -q "RUNNER_COMPOSE"; then
    echo "FALHA: HD2 não referencia RUNNER_COMPOSE no ciclo de recuperação." >&2
    exit 1
fi
if ! echo "$HD2_SECTION" | grep -q "sanitize_sccache"; then
    echo "FALHA: HD2 não executa sanitize_sccache." >&2
    exit 1
fi
if ! echo "$HD2_SECTION" | grep -q "recover_forgejo_jobs"; then
    echo "FALHA: HD2 não executa recover_forgejo_jobs." >&2
    exit 1
fi
echo "  [PASS] Desacoplamento entre HD1 (Mídia) e HD2 (Dev/CI/Forgejo) auditado com sucesso."

echo "=== [TEST] 5. Teste unitário hermético da função sanitize_sccache ==="
MOCK_DIR=$(mktemp -d)
trap 'rm -rf "$MOCK_DIR"' EXIT

# Simular estrutura do sccache com arquivos corrompidos e travas pendentes
mkdir -p "$MOCK_DIR/sccache/a" "$MOCK_DIR/sccache/b"
touch "$MOCK_DIR/sccache/stale.lock"
touch "$MOCK_DIR/sccache/incomplete.tmp"
touch "$MOCK_DIR/sccache/.hidden.tmp"
touch "$MOCK_DIR/sccache/a/valid_cache_object"

# Extrair e executar apenas a função sanitize_sccache em ambiente isolado
LOG_TAG="test-hd-automount"
# shellcheck disable=SC1090
source <(grep -A 35 "sanitize_sccache()" "$RECOVERY_SCRIPT" | sed -n '/sanitize_sccache()/,/^}/p')

# Executar sanitização no diretório mock
sanitize_sccache "$MOCK_DIR/sccache"

# Asserções de integridade
if [ -f "$MOCK_DIR/sccache/stale.lock" ]; then
    echo "FALHA: Arquivo de trava stale.lock não foi removido." >&2
    exit 1
fi

if [ -f "$MOCK_DIR/sccache/incomplete.tmp" ]; then
    echo "FALHA: Arquivo temporário incomplete.tmp não foi removido." >&2
    exit 1
fi

if [ ! -f "$MOCK_DIR/sccache/a/valid_cache_object" ]; then
    echo "FALHA: Objeto de cache válido foi indevidamente removido." >&2
    exit 1
fi

# Validar que todos os subdiretórios hexadecimais obrigatórios existem
for hex in 0 1 2 3 4 5 6 7 8 9 a b c d e f preprocessor; do
    if [ ! -d "$MOCK_DIR/sccache/$hex" ]; then
        echo "FALHA: Subpasta hexadecimal '$hex' não foi assegurada pela sanitização." >&2
        exit 1
    fi
done

echo "=== [TEST] Sucesso! Todas as asserções de recovery e resiliência foram aprovadas. ==="
exit 0
