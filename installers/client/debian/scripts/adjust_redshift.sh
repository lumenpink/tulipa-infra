#!/usr/bin/env bash

# Arquivos de estado temporários
TMP_DIR="${TMPDIR:-/tmp}"
STATE_FILE="${TMP_DIR}/redshift_temp"

# Configurações padrão
DEFAULT_TEMP=3700
MIN_TEMP=2500
MAX_TEMP=6500
STEP=500
GAMMA="1.2" # Compensação de brilho via gama para evitar tela escura

# Ler a temperatura atual
if [ -f "$STATE_FILE" ]; then
    CURRENT_TEMP=$(cat "$STATE_FILE")
else
    CURRENT_TEMP=$DEFAULT_TEMP
fi

ACTION=$1

case "$ACTION" in
    init)
        # Inicialização (usado no boot do i3wm)
        echo "$DEFAULT_TEMP" > "$STATE_FILE"
        redshift -P -O "$DEFAULT_TEMP"K -b 1.0 -g "$GAMMA"
        # Sinalizar atualização para o i3blocks (sinal 12)
        pkill -RTMIN+12 i3blocks || true
        ;;
    up)
        # Aumentar temperatura (mais fria / clara)
        NEW_TEMP=$((CURRENT_TEMP + STEP))
        if [ "$NEW_TEMP" -gt "$MAX_TEMP" ]; then
            NEW_TEMP=$MAX_TEMP
        fi
        echo "$NEW_TEMP" > "$STATE_FILE"
        redshift -P -O "$NEW_TEMP"K -b 1.0 -g "$GAMMA"
        # Sinalizar atualização para o i3blocks (sinal 12)
        pkill -RTMIN+12 i3blocks || true
        ;;
    down)
        # Diminuir temperatura (mais quente / vermelha)
        NEW_TEMP=$((CURRENT_TEMP - STEP))
        if [ "$NEW_TEMP" -lt "$MIN_TEMP" ]; then
            NEW_TEMP=$MIN_TEMP
        fi
        echo "$NEW_TEMP" > "$STATE_FILE"
        redshift -P -O "$NEW_TEMP"K -b 1.0 -g "$GAMMA"
        # Sinalizar atualização para o i3blocks (sinal 12)
        pkill -RTMIN+12 i3blocks || true
        ;;
    *)
        echo "Uso: $0 {init|up|down}"
        exit 1
        ;;
esac
