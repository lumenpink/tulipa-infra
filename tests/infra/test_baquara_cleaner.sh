#!/usr/bin/env bash
# ==============================================================================
# Teste de validação da rotina diária de limpeza (Hermético)
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

CLEANER_SCRIPT="$REPO_ROOT/scripts/baquara-cleaner.sh"

echo "=== [TEST] 1. Validando existência e permissões do baquara-cleaner ==="
if [ ! -f "$CLEANER_SCRIPT" ]; then
    echo "FALHA: Script canônico $CLEANER_SCRIPT não existe." >&2
    exit 1
fi

if [ ! -x "$CLEANER_SCRIPT" ]; then
    echo "FALHA: Script canônico $CLEANER_SCRIPT não possui permissão de execução (+x)." >&2
    exit 1
fi

if ! bash -n "$CLEANER_SCRIPT"; then
    echo "FALHA: Erro de sintaxe detectado em $CLEANER_SCRIPT." >&2
    exit 1
fi

echo "=== [TEST] 2. Validando contratos de execução e segurança ==="
# Deve rodar cargo clean no contexto do usuário lumen
if ! grep -q 'su - lumen -c' "$CLEANER_SCRIPT"; then
    echo "FALHA: Script não delega execução do cargo clean para o usuário lumen via su." >&2
    exit 1
fi

# Deve conter limite de 3GB (3145728 KB)
if ! grep -q '3145728' "$CLEANER_SCRIPT"; then
    echo "FALHA: Script não contém o limiar de 3GB para pastas target." >&2
    exit 1
fi

# Deve conter trava de 15 dias para volumes do docker
if ! grep -q '15 days ago' "$CLEANER_SCRIPT"; then
    echo "FALHA: Script não filtra volumes do docker com janela de 15 dias." >&2
    exit 1
fi

# Deve referenciar o repositório consolidado tulipa-infra no backup do Forgejo
if ! grep -q 'tulipa-infra/scripts/backup_forgejo.sh' "$CLEANER_SCRIPT"; then
    echo "FALHA: Script não aponta para tulipa-infra no backup do Forgejo." >&2
    exit 1
fi

echo "SUCESSO: Todos os testes de contrato do baquara-cleaner passaram!"
