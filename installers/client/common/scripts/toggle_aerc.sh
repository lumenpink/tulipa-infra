#!/usr/bin/env bash

# Verificar se existe alguma janela com a classe de instância "aerc_scratch" no i3wm
IF_EXISTS=$(i3-msg -t get_tree | grep -q '"instance":"aerc_scratch"' && echo "yes" || echo "no")

if [ "$IF_EXISTS" = "yes" ]; then
    # Alterna a exibição e força a centralização e tamanho (95%x95%)
    i3-msg '[instance="aerc_scratch"] scratchpad show, move position center, resize set 95 ppt 95 ppt'
else
    # Se ela não existe, notificamos e iniciamos uma nova
    notify-send -t 1500 "i3wm" "Iniciando Aerc no Scratchpad (st)..."
    
    # Inicia o Aerc em um st especial com as classes corretas
    st -n aerc_scratch -c aerc_scratch -e aerc &
    
    # Aguarda o registro
    sleep 0.4
    
    # Traz para a tela
    i3-msg '[instance="aerc_scratch"] scratchpad show, move position center, resize set 95 ppt 95 ppt'
fi
