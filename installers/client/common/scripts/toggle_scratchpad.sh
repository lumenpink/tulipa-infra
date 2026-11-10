#!/usr/bin/env bash

# Verificar se existe alguma janela com a classe de instância "scratchpad" no i3wm
IF_EXISTS=$(i3-msg -t get_tree | grep -q '"instance":"scratchpad"' && echo "yes" || echo "no")

if [ "$IF_EXISTS" = "yes" ]; then
    # Alterna a exibição e força o reposicionamento no centro e tamanho correto (95%x95%) toda vez que for exibida
    i3-msg '[instance="scratchpad"] scratchpad show, move position center, resize set 95 ppt 95 ppt'
else
    # Se ela não existe (foi fechada ou travou), notificamos o usuário e iniciamos uma nova
    notify-send -t 1500 "i3wm" "Iniciando terminal Quake (st)..."
    
    # Inicia o st com a instância e classe corretas
    st -n scratchpad -c scratchpad &
    
    # Aguarda um pequeno momento para a janela ser registrada no i3
    sleep 0.4
    
    # Traz a janela para a tela forçando o centro e tamanho correto
    i3-msg '[instance="scratchpad"] scratchpad show, move position center, resize set 95 ppt 95 ppt'
fi
