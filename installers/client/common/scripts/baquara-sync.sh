#!/bin/bash
# baquara-sync.sh - Sincronização incremental periódica do RAG Baquara
# Indexa código (~/src) e notas (~/obsidian) sem re-processar arquivos inalterados (cache SHA-256)

BAQUARA_BIN="${HOME}/.local/bin/baquara"

if [ ! -x "$BAQUARA_BIN" ]; then
    exit 0
fi

# 1. Sincronizar código-fonte em ~/src
if [ -d "${HOME}/src" ]; then
    "$BAQUARA_BIN" index "${HOME}/src" >/dev/null 2>&1 || true
fi

# 2. Sincronizar notas do Obsidian
if [ -d "${HOME}/obsidian" ]; then
    "$BAQUARA_BIN" index "${HOME}/obsidian" >/dev/null 2>&1 || true
fi
