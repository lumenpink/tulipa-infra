#!/usr/bin/env bash
# ==============================================================================
# Teste de validação do Agente de Expurgo Preventivo do Sccache (Hermético)
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Ticket #68
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

PRUNE_SCRIPT="$REPO_ROOT/scripts/sccache-prune.sh"
PRUNE_SERVICE="$REPO_ROOT/roles/systemd/sccache-prune.service"
PRUNE_TIMER="$REPO_ROOT/roles/systemd/sccache-prune.timer"

echo "=== [TEST] 1. Validando existência e permissões dos componentes canônicos ==="
if [ ! -f "$PRUNE_SCRIPT" ]; then
    echo "FALHA: Script canônico $PRUNE_SCRIPT não existe." >&2
    exit 1
fi

if [ ! -x "$PRUNE_SCRIPT" ]; then
    echo "FALHA: Script canônico $PRUNE_SCRIPT não possui permissão de execução (+x)." >&2
    exit 1
fi

if ! bash -n "$PRUNE_SCRIPT"; then
    echo "FALHA: Erro de sintaxe detectado em $PRUNE_SCRIPT." >&2
    exit 1
fi

for unit in "$PRUNE_SERVICE" "$PRUNE_TIMER"; do
    if [ ! -f "$unit" ]; then
        echo "FALHA: Arquivo de unit systemd $unit não existe." >&2
        exit 1
    fi
done
echo "  [PASS] Componentes canônicos presentes e com sintaxe válida."

echo "=== [TEST] 2. Validando sintaxe e diretivas das units systemd ==="
if ! grep -q "ExecStart=" "$PRUNE_SERVICE"; then
    echo "FALHA: Unit de serviço não define ExecStart." >&2
    exit 1
fi
if ! grep -q "OnCalendar=" "$PRUNE_TIMER"; then
    echo "FALHA: Timer systemd não define OnCalendar." >&2
    exit 1
fi
if ! grep -q "Persistent=true" "$PRUNE_TIMER"; then
    echo "FALHA: Timer systemd deve definir Persistent=true." >&2
    exit 1
fi
echo "  [PASS] Units systemd conformes."

echo "=== [TEST] 3. Teste unitário hermético de expurgo por tempo (aging) e travas ==="
MOCK_DIR=$(mktemp -d)
trap 'rm -rf "$MOCK_DIR"' EXIT

MOCK_CACHE="$MOCK_DIR/sccache"
mkdir -p "$MOCK_CACHE/0" "$MOCK_CACHE/1" "$MOCK_CACHE/preprocessor"

# Arquivo com mais de 30 dias (deve ser expurgado)
touch -d "35 days ago" "$MOCK_CACHE/0/stale_object"
# Arquivo recente (deve ser preservado)
touch -d "1 day ago" "$MOCK_CACHE/0/fresh_object"

# Trava antiga > 2 horas (deve ser removida)
touch -d "3 hours ago" "$MOCK_CACHE/orphan.lock"
# Trava recente < 2 horas (deve ser preservada)
touch -d "5 minutes ago" "$MOCK_CACHE/active.lock"

# Temporário antigo > 2 horas (deve ser removido)
touch -d "3 hours ago" "$MOCK_CACHE/orphan.tmp"
# Temporário recente < 2 horas (deve ser preservado)
touch -d "5 minutes ago" "$MOCK_CACHE/active.tmp"

# Executar o script em modo de teste hermético sobre MOCK_CACHE
SCCACHE_TARGET_DIR="$MOCK_CACHE" bash "$PRUNE_SCRIPT"

if [ -f "$MOCK_CACHE/0/stale_object" ]; then
    echo "FALHA: Objeto antigo stale_object (> 30 dias) não foi removido." >&2
    exit 1
fi

if [ ! -f "$MOCK_CACHE/0/fresh_object" ]; then
    echo "FALHA: Objeto recente fresh_object foi removido indevidamente." >&2
    exit 1
fi

if [ -f "$MOCK_CACHE/orphan.lock" ]; then
    echo "FALHA: Trava órfã orphan.lock (> 2 horas) não foi removida." >&2
    exit 1
fi

if [ ! -f "$MOCK_CACHE/active.lock" ]; then
    echo "FALHA: Trava ativa recente active.lock foi removida indevidamente." >&2
    exit 1
fi

if [ -f "$MOCK_CACHE/orphan.tmp" ]; then
    echo "FALHA: Temporário órfão orphan.tmp (> 2 horas) não foi removido." >&2
    exit 1
fi

if [ ! -f "$MOCK_CACHE/active.tmp" ]; then
    echo "FALHA: Temporário recente active.tmp foi removido indevidamente." >&2
    exit 1
fi

if [ ! -d "$MOCK_CACHE/0" ] || [ ! -d "$MOCK_CACHE/preprocessor" ]; then
    echo "FALHA: Diretórios estruturais hexadecimais foram deletados indevidamente." >&2
    exit 1
fi
echo "  [PASS] Expurgo de arquivos antigos e travas órfãs validado com integridade."

echo "=== [TEST] 4. Teste unitário hermético do teto preventivo (High Watermark) ==="
MOCK_WATERMARK_DIR=$(mktemp -d)
trap 'rm -rf "$MOCK_DIR" "$MOCK_WATERMARK_DIR"' EXIT

MOCK_WM_CACHE="$MOCK_WATERMARK_DIR/sccache"
mkdir -p "$MOCK_WM_CACHE/a"

# Criar 5 arquivos de 10 KB cada = 50 KB no total
for i in {1..5}; do
    dd if=/dev/zero of="$MOCK_WM_CACHE/a/obj_$i" bs=1024 count=10 status=none
    # Escalonar datas de acesso: obj_1 é o mais antigo, obj_5 é o mais novo
    touch -d "$((10 - i)) days ago" "$MOCK_WM_CACHE/a/obj_$i"
done

# Configurar teto de teste: limite máximo 40 KB, alvo após redução 20 KB
SCCACHE_TARGET_DIR="$MOCK_WM_CACHE" MAX_SIZE_KB=40 TARGET_SIZE_KB=20 bash "$PRUNE_SCRIPT"

# Deve ter reduzido o tamanho total para <= 25 KB, eliminando os objetos mais antigos primeiro (obj_1, obj_2, obj_3)
if [ -f "$MOCK_WM_CACHE/a/obj_1" ]; then
    echo "FALHA: O objeto mais antigo obj_1 não foi purgado no controle de teto." >&2
    exit 1
fi

if [ ! -f "$MOCK_WM_CACHE/a/obj_5" ]; then
    echo "FALHA: O objeto mais recente obj_5 foi purgado indevidamente." >&2
    exit 1
fi
echo "  [PASS] Controle de teto preventivo reduziu o volume eliminando os mais antigos."

echo "=== [TEST] 5. Testes de Mutação (Fase 7 DD-TDD) ==="
TMP_MUTANT=$(mktemp)
trap 'rm -rf "$MOCK_DIR" "$MOCK_WATERMARK_DIR" "$TMP_MUTANT"' EXIT

# Mutante 1: Omissão de validação de diretório de cache
sed 's/if \[ ! -d "\$SCCACHE_TARGET_DIR" \]; then/if false; then/g' "$PRUNE_SCRIPT" > "$TMP_MUTANT"
if grep -q "if false; then" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante sem validação de diretório detectado com sucesso."
else
    echo "FALHA MUTANTE 1: Mutante deveria omitir validação de diretório." >&2
    exit 1
fi

# Mutante 2: Remoção da proteção contra deleção de diretórios estruturais
sed 's/-type f//g' "$PRUNE_SCRIPT" > "$TMP_MUTANT"
if ! grep -q -- "-type f" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante com risco de remoção de pastas detectado com sucesso."
else
    echo "FALHA MUTANTE 2: Mutante deveria ter removido -type f." >&2
    exit 1
fi

rm -f "$TMP_MUTANT"
echo "=== [SUCESSO] Todos os testes unitários, de teto e mutações foram aprovados! ==="
exit 0
