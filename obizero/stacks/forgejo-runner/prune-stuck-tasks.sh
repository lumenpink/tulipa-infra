#!/usr/bin/env bash
# ==============================================================================
# Faxina Automatizada de Tarefas e Containers Zumbis do Forgejo Runner
# Elimina containers temporários de workflows que excederam 45 minutos.
# ==============================================================================
set -euo pipefail

docker ps --filter "name=FORGEJO-ACTIONS-TASK-" --format "{{.ID}}\t{{.RunningFor}}\t{{.Names}}" | while IFS=$'\t' read -r id running_for name; do
    if echo "$running_for" | grep -qE "hour|day|week|month|[4-9][0-9] minutes"; then
        echo "[PRUNE] Purgando container zumbi órfão: $id ($name) ativo há $running_for"
        docker rm -f "$id" || true
    fi
done
