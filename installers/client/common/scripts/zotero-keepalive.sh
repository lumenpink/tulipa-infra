#!/usr/bin/env bash
# Mantém o Zotero aberto (always-on) para o Better BibTeX processar a fila.
# Chamado na abertura da sessão (i3_config) e a cada 5 minutos pela cron do usuário.
# Idempotente: se o processo já existe, não faz nada.
set -u
export DISPLAY="${DISPLAY:-:0}"

if pgrep -x zotero-bin >/dev/null 2>&1 || pgrep -f '/opt/zotero/zotero' >/dev/null 2>&1; then
    exit 0
fi

command -v zotero >/dev/null 2>&1 || exit 0
nohup zotero >/dev/null 2>&1 &
exit 0
