#!/usr/bin/env bash

CLASS_NAME=$1
EXEC_CMD=$2

# Tratar caso o nome do executável não tenha sido passado
if [ -z "$EXEC_CMD" ]; then
    EXEC_CMD=$(echo "$CLASS_NAME" | tr '[:upper:]' '[:lower:]')
fi

# Buscar na árvore de janelas do i3wm de forma case-insensitive
# O i3-msg -t get_tree retorna a árvore JSON. Buscamos pela classe da janela.
IF_EXISTS=$(i3-msg -t get_tree | grep -qi "\"class\":\"$CLASS_NAME\"" && echo "yes" || echo "no")

if [ "$IF_EXISTS" = "yes" ]; then
    # Se a janela já existe, traz o foco para ela (usando expressão regular case-insensitive (?i))
    echo "-> Janela encontrada. Focando em [class=\"(?i)$CLASS_NAME\"]"
    i3-msg "[class=\"(?i)$CLASS_NAME\"] focus"
else
    # Se não existe, executa o comando em background
    echo "-> Janela não encontrada. Executando: $EXEC_CMD"
    eval "$EXEC_CMD &"
fi
