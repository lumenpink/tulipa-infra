#!/usr/bin/env bash
# Script para gerar mensagem de commit com Gemini no Lazygit

TMP_DIR="${TMPDIR:-/tmp}"
mkdir -p "$TMP_DIR" 2>/dev/null || true
TEMP_MSG="${TMP_DIR}/gemini_commit_msg"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY_SCRIPT="${SCRIPT_DIR}/generate_commit.py"
if [ ! -f "$PY_SCRIPT" ]; then
    PY_SCRIPT="${HOME}/.config/i3/scripts/generate_commit.py"
fi

python3 "$PY_SCRIPT" > "$TEMP_MSG"

if [ $? -eq 0 ] && [ -s "$TEMP_MSG" ]; then
    # Abre o commit no editor padrão do Git com o texto pré-preenchido
    git commit -e -F "$TEMP_MSG"
else
    echo ""
    echo "=================================================="
    echo "Pressione qualquer tecla para retornar ao Lazygit..."
    read -n 1
fi
