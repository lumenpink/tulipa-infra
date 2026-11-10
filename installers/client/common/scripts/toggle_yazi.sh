#!/usr/bin/env bash

# Verificar se existe alguma janela com a classe de instância "yazi_scratch" no i3wm
IF_EXISTS=$(i3-msg -t get_tree | grep -q '"instance":"yazi_scratch"' && echo "yes" || echo "no")

if [ "$IF_EXISTS" = "yes" ]; then
    # Alterna a exibição e força a centralização e tamanho (95%x95%)
    i3-msg '[instance="yazi_scratch"] scratchpad show, move position center, resize set 95 ppt 95 ppt'
else
    # Se ela não existe, notificamos e iniciamos uma nova
    notify-send -t 1500 "i3wm" "Iniciando Yazi no Scratchpad (st)..."
    
    # Inicia o Yazi em um st especial com as classes corretas
    st -n yazi_scratch -c yazi_scratch -e yazi &
    
    # Aguarda o registro
    sleep 0.4
    
    # Traz para a tela
    i3-msg '[instance="yazi_scratch"] scratchpad show, move position center, resize set 95 ppt 95 ppt'
fi
