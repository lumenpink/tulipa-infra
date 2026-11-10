#!/usr/bin/env bash
# Verificar se existe alguma janela com a classe de instância "tuitata_scratch" no i3wm
IF_EXISTS=$(i3-msg -t get_tree 2>/dev/null | grep -q '"instance":"tuitata_scratch"' && echo "yes" || echo "no")

if [ "$IF_EXISTS" = "yes" ]; then
    # Alterna a exibição e força a centralização e tamanho (95%x95%)
    i3-msg '[instance="tuitata_scratch"] scratchpad show, move position center, resize set 95 ppt 95 ppt'
else
    # Inicia o Tuitatá em um st especial com as classes corretas
    st -n tuitata_scratch -c tuitata_scratch -e tt &
    sleep 0.3
    i3-msg '[instance="tuitata_scratch"] scratchpad show, move position center, resize set 95 ppt 95 ppt'
fi
