#!/usr/bin/env bash

ACTION=$1

case "$ACTION" in
    volup)
        # Aumentar volume em 5% via ALSA amixer
        amixer set Master 5%+ > /dev/null
        # Obter volume atual como número inteiro
        VOL_VAL=$(amixer get Master | grep -Po '\d+(?=%)' | head -n1 || echo "0")
        # Enviar notificação com barra de progresso
        notify-send -t 1000 -h string:x-canonical-private-synchronous:volume -h int:value:"$VOL_VAL" "Volume" "Volume: $VOL_VAL%"
        # Enviar sinal para atualizar o i3blocks (sinal 10)
        pkill -RTMIN+10 i3blocks || true
        ;;
    voldown)
        # Diminuir volume em 5% via ALSA amixer
        amixer set Master 5%- > /dev/null
        # Obter volume atual
        VOL_VAL=$(amixer get Master | grep -Po '\d+(?=%)' | head -n1 || echo "0")
        # Enviar notificação
        notify-send -t 1000 -h string:x-canonical-private-synchronous:volume -h int:value:"$VOL_VAL" "Volume" "Volume: $VOL_VAL%"
        # Enviar sinal para atualizar o i3blocks (sinal 10)
        pkill -RTMIN+10 i3blocks || true
        ;;
    mute)
        # Alternar Mudo via ALSA amixer
        amixer set Master toggle > /dev/null
        # Verificar estado (se contiver [off] está mutado)
        IS_MUTE=$(amixer get Master | grep -q '\[off\]' && echo "yes" || echo "no")
        if [ "$IS_MUTE" = "yes" ]; then
            notify-send -t 1000 -h string:x-canonical-private-synchronous:volume "Mudo" "Áudio Silenciado 🔇"
        else
            VOL_VAL=$(amixer get Master | grep -Po '\d+(?=%)' | head -n1 || echo "0")
            notify-send -t 1000 -h string:x-canonical-private-synchronous:volume -h int:value:"$VOL_VAL" "Mudo" "Áudio Ativado 🔊 ($VOL_VAL%)"
        fi
        # Enviar sinal para atualizar o i3blocks (sinal 10)
        pkill -RTMIN+10 i3blocks || true
        ;;
    brightup)
        # Aumentar brilho em 10% via brightnessctl
        brightnessctl set +10% > /dev/null
        # Obter brilho atual
        BRIGHT_VAL=$(brightnessctl -m | cut -d, -f4 | tr -d '%' || echo "0")
        # Enviar notificação com barra de progresso
        notify-send -t 1000 -h string:x-canonical-private-synchronous:brightness -h int:value:"$BRIGHT_VAL" "Brilho" "Brilho: $BRIGHT_VAL%"
        # Enviar sinal para atualizar o i3blocks (sinal 11)
        pkill -RTMIN+11 i3blocks || true
        ;;
    brightdown)
        # Diminuir brilho em 10% via brightnessctl
        brightnessctl set 10%- > /dev/null
        # Obter brilho atual
        BRIGHT_VAL=$(brightnessctl -m | cut -d, -f4 | tr -d '%' || echo "0")
        # Enviar notificação
        notify-send -t 1000 -h string:x-canonical-private-synchronous:brightness -h int:value:"$BRIGHT_VAL" "Brilho" "Brilho: $BRIGHT_VAL%"
        # Enviar sinal para atualizar o i3blocks (sinal 11)
        pkill -RTMIN+11 i3blocks || true
        ;;
    *)
        echo "Uso: $0 {volup|voldown|mute|brightup|brightdown}"
        exit 1
        ;;
esac
