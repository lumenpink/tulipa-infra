#!/usr/bin/env bash
# TESTE: LAUDA_OLLAMA_KEEP_ALIVE >= 30m para evitar cold-start de 60s+ no bge-m3 (#134)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE="$REPO_ROOT/obizero/stacks/mail/compose.yaml"

grep -q 'LAUDA_OLLAMA_KEEP_ALIVE=30m' "$COMPOSE"
echo "OK: LAUDA_OLLAMA_KEEP_ALIVE=30m configurado em mail/compose.yaml"
