#!/usr/bin/env bash
# Verifica se existe janela com a classe "Zotero" no i3wm
IF_EXISTS=$(i3-msg -t get_tree 2>/dev/null | grep -q '"class":"Zotero"' && echo "yes" || echo "no")

if [ "$IF_EXISTS" = "yes" ]; then
    # Alterna a exibição e centraliza
    i3-msg '[class="Zotero"] scratchpad show, move position center'
else
    # Sobe o Zotero (a regra for_window manda a janela pro scratchpad)
    zotero &
    sleep 1
    i3-msg '[class="Zotero"] scratchpad show, move position center'
fi
