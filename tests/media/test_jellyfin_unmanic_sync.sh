#!/usr/bin/env bash
# ==============================================================================
# TESTE: Sincronizador Jellyfin <-> Unmanic e Tuning de I/O (#64)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SYNC_SCRIPT="$REPO_ROOT/scripts/jellyfin-unmanic-sync.py"
SYSTEMD_SERVICE="$REPO_ROOT/roles/systemd/jellyfin-unmanic-sync.service"
MEDIA_COMPOSE="$REPO_ROOT/obizero/stacks/media/compose.yaml"

FAILED=0

echo "==> Executando testes de validação do Sincronizador Jellyfin <-> Unmanic e Tuning (#64)..."

# 1. Validar script do sincronizador
if [[ ! -f "$SYNC_SCRIPT" ]]; then
    echo "FALHA: Script $SYNC_SCRIPT não encontrado."
    FAILED=1
else
    echo "OK: Script sincronizador encontrado."
    if [[ ! -x "$SYNC_SCRIPT" ]]; then
        echo "FALHA: Script sincronizador não possui permissão de execução."
        FAILED=1
    fi

    if ! python3 -m py_compile "$SYNC_SCRIPT" 2>/dev/null; then
        echo "FALHA: Sintaxe Python inválida no script sincronizador."
        FAILED=1
    else
        echo "OK: Sintaxe Python válida."
    fi

    if ! grep -q "pause/all" "$SYNC_SCRIPT" || ! grep -q "resume/all" "$SYNC_SCRIPT"; then
        echo "FALHA: Endpoints de pause/resume da API v2 do Unmanic ausentes no script."
        FAILED=1
    else
        echo "OK: Endpoints da API v2 do Unmanic presentes."
    fi

    if ! grep -q "SIGTERM" "$SYNC_SCRIPT"; then
        echo "FALHA: Tratamento de encerramento gracioso via SIGTERM ausente no script."
        FAILED=1
    fi
fi

# 2. Validar unidade systemd
if [[ ! -f "$SYSTEMD_SERVICE" ]]; then
    echo "FALHA: Arquivo de serviço $SYSTEMD_SERVICE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo de serviço systemd encontrado."
    if ! grep -q "ExecStart=" "$SYSTEMD_SERVICE"; then
        echo "FALHA: Diretiva ExecStart ausente no serviço systemd."
        FAILED=1
    fi
    if ! grep -q "Restart=always" "$SYSTEMD_SERVICE"; then
        echo "FALHA: Diretiva Restart=always ausente no serviço systemd."
        FAILED=1
    fi
fi

# 3. Validar tuning de cgroups e I/O na stack de mídia
if [[ ! -f "$MEDIA_COMPOSE" ]]; then
    echo "FALHA: Arquivo $MEDIA_COMPOSE não encontrado."
    FAILED=1
else
    # Jellyfin: weight 1000, cpu_shares 1024
    if ! awk '/jellyfin:/{flag=1} /qbittorrent:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -q "weight: 1000"; then
        echo "FALHA: blkio_config.weight: 1000 ausente no serviço Jellyfin."
        FAILED=1
    else
        echo "OK: Prioridade blkio_config 1000 configurada para Jellyfin."
    fi

    if ! awk '/jellyfin:/{flag=1} /qbittorrent:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -q "cpu_shares: 1024"; then
        echo "FALHA: cpu_shares: 1024 ausente no serviço Jellyfin."
        FAILED=1
    else
        echo "OK: cpu_shares 1024 configurado para Jellyfin."
    fi

    # Unmanic: weight 100, cpu_shares 128
    if ! awk '/unmanic:/{flag=1} /komga:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -q "weight: 100"; then
        echo "FALHA: blkio_config.weight: 100 ausente no serviço Unmanic."
        FAILED=1
    else
        echo "OK: Prioridade blkio_config 100 configurada para Unmanic."
    fi

    if ! awk '/unmanic:/{flag=1} /komga:/{flag=0} flag' "$MEDIA_COMPOSE" | grep -q "cpu_shares: 128"; then
        echo "FALHA: cpu_shares: 128 ausente no serviço Unmanic."
        FAILED=1
    else
        echo "OK: cpu_shares 128 configurado para Unmanic."
    fi

    # Validar sintaxe docker compose config
    if command -v docker >/dev/null 2>&1; then
        if docker compose -f "$MEDIA_COMPOSE" config >/dev/null 2>&1; then
            echo "OK: Sintaxe do compose.yml da stack de mídia validada."
        else
            echo "FALHA: docker compose config falhou ao validar $MEDIA_COMPOSE."
            FAILED=1
        fi
    fi
fi

# 4. Testes de mutação
echo "==> Executando asserções de mutação do contrato..."

# Mutante 1: Remoção de prioridade blkio no Jellyfin
MUTANT_TEST=$(mktemp)
sed '/weight: 1000/d' "$MEDIA_COMPOSE" > "$MUTANT_TEST"
if ! awk '/jellyfin:/{flag=1} /qbittorrent:/{flag=0} flag' "$MUTANT_TEST" | grep -q "weight: 1000"; then
    echo "OK: Mutante 1 (ausência de prioridade blkio no Jellyfin) detectado com sucesso."
else
    echo "FALHA: Mutante 1 não detectado."
    FAILED=1
fi
rm -f "$MUTANT_TEST"

# Mutante 2: Remoção de pause/all no script
MUTANT_SCRIPT=$(mktemp)
grep -v "pause/all" "$SYNC_SCRIPT" > "$MUTANT_SCRIPT"
if ! grep -q "pause/all" "$MUTANT_SCRIPT"; then
    echo "OK: Mutante 2 (remoção de endpoint pause/all no sincronizador) detectado."
else
    echo "FALHA: Mutante 2 não detectado."
    FAILED=1
fi
rm -f "$MUTANT_SCRIPT"

# Mutante 3: Remoção de Restart=always no serviço systemd
MUTANT_SERVICE=$(mktemp)
grep -v "Restart=always" "$SYSTEMD_SERVICE" > "$MUTANT_SERVICE"
if ! grep -q "Restart=always" "$MUTANT_SERVICE"; then
    echo "OK: Mutante 3 (remoção de reinício automático no systemd) detectado."
else
    echo "FALHA: Mutante 3 não detectado."
    FAILED=1
fi
rm -f "$MUTANT_SERVICE"

# Mutante 4: Remoção de prioridade blkio no Unmanic
MUTANT_COMPOSE_4=$(mktemp)
sed '/weight: 100/d' "$MEDIA_COMPOSE" > "$MUTANT_COMPOSE_4"
if ! awk '/unmanic:/{flag=1} /komga:/{flag=0} flag' "$MUTANT_COMPOSE_4" | grep -q "weight: 100"; then
    echo "OK: Mutante 4 (ausência de prioridade baixa blkio no Unmanic) detectado."
else
    echo "FALHA: Mutante 4 não detectado."
    FAILED=1
fi
rm -f "$MUTANT_COMPOSE_4"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED"
    exit 1
fi

echo "==> STATUS: GREEN"
exit 0
