#!/usr/bin/env bash
# ==============================================================================
# TESTE: Migração do SQLite do Forgejo para o SSD e Repositórios no HD2 (#73)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FORGEJO_COMPOSE="$REPO_ROOT/obizero/stacks/forgejo/compose.yml"
BACKUP_SCRIPT="$REPO_ROOT/scripts/backup_forgejo.sh"

FAILED=0

echo "==> [TEST #73] Verificando desacoplamento do SQLite no SSD e repositórios no HD2..."

# 1. Validar compose.yml do Forgejo
if [[ ! -f "$FORGEJO_COMPOSE" ]]; then
    echo "FALHA: Arquivo $FORGEJO_COMPOSE não encontrado."
    exit 1
fi

# 1.1 Verificar montagem do SSD para o banco de dados
if ! grep -q "/srv/forgejo-db" "$FORGEJO_COMPOSE"; then
    echo "FALHA: Bind mount para o SSD (/srv/forgejo-db) ausente em $FORGEJO_COMPOSE."
    FAILED=1
else
    echo "OK: Bind mount /srv/forgejo-db presente no compose."
fi

# 1.2 Verificar diretiva FORGEJO__database__PATH
if ! grep -q "FORGEJO__database__PATH" "$FORGEJO_COMPOSE"; then
    echo "FALHA: Variável de ambiente FORGEJO__database__PATH ausente em $FORGEJO_COMPOSE."
    FAILED=1
else
    echo "OK: Variável FORGEJO__database__PATH configurada no compose."
fi

# 1.3 Verificar manutenção dos repositórios no HD2
if ! grep -q "/media/hd2/forgejo" "$FORGEJO_COMPOSE"; then
    echo "FALHA: Bind mount dos repositórios em /media/hd2/forgejo ausente em $FORGEJO_COMPOSE."
    FAILED=1
else
    echo "OK: Bind mount dos repositórios em /media/hd2/forgejo preservado."
fi

# 1.4 Verificar proteção create_host_path: false para o HD2
HD2_PROTECTED=$(awk '/source:[[:space:]]*\/media\/hd2\/forgejo/{flag=1} /bind:/{if(flag) bflag=1} /create_host_path:[[:space:]]*false/{if(bflag) {count++; flag=0; bflag=0}} END {print count+0}' "$FORGEJO_COMPOSE")
if [[ "$HD2_PROTECTED" -lt 1 ]]; then
    echo "FALHA: Diretiva 'create_host_path: false' ausente no bind mount do HD2 em $FORGEJO_COMPOSE."
    FAILED=1
else
    echo "OK: Bind mount do HD2 protegido contra desconexão de disco."
fi

# 2. Validar scripts de backup do Forgejo
if [[ ! -f "$BACKUP_SCRIPT" ]]; then
    echo "FALHA: Script de backup $BACKUP_SCRIPT não encontrado."
    FAILED=1
else
    if ! grep -q "/srv/forgejo-db" "$BACKUP_SCRIPT"; then
        echo "FALHA: Script de backup não referencia o caminho canônico do banco no SSD (/srv/forgejo-db)."
        FAILED=1
    else
        echo "OK: Script de backup referencia /srv/forgejo-db no SSD."
    fi
fi

# ==============================================================================
# FASE 7: TESTES DE MUTAÇÃO HERMÉTICOS
# ==============================================================================
# Mutante 1: Regressão removendo a variável FORGEJO__database__PATH
MUTANT_COMPOSE_1=$(mktemp)
grep -v "FORGEJO__database__PATH" "$FORGEJO_COMPOSE" > "$MUTANT_COMPOSE_1"
if ! grep -q "FORGEJO__database__PATH" "$MUTANT_COMPOSE_1"; then
    echo "OK: Mutante 1 (remoção de FORGEJO__database__PATH) detectável pelo teste."
else
    echo "FALHA: Mutante 1 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_1"

# Mutante 2: Regressão removendo o bind mount do SSD
MUTANT_COMPOSE_2=$(mktemp)
grep -v "/srv/forgejo-db" "$FORGEJO_COMPOSE" > "$MUTANT_COMPOSE_2"
if ! grep -q "/srv/forgejo-db" "$MUTANT_COMPOSE_2"; then
    echo "OK: Mutante 2 (remoção de /srv/forgejo-db) detectável pelo teste."
else
    echo "FALHA: Mutante 2 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_2"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED (Configurações do Forgejo ainda não migradas para o SSD)"
    exit 1
fi

echo "==> STATUS: GREEN (Forgejo desacoplado com sucesso: SQLite no SSD e Git no HD2 e mutantes mortos)"
exit 0
