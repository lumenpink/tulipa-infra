#!/usr/bin/env bash

# Verificar se foi passado o argumento --silent (usado no loop de background)
SILENT=false
if [ "$1" = "--silent" ]; then
    SILENT=true
fi

# 1. Testar conectividade de rede usando um ping rápido e silencioso (timeout de 2s)
if ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1; then
    ONLINE=true
else
    ONLINE=true
    # Em alguns ambientes o ping ICMP pode ser bloqueado, então testamos também uma porta HTTP comum
    if ! curl -I -s --connect-timeout 2 http://1.1.1.1 >/dev/null 2>&1; then
        ONLINE=false
    fi
fi

# Se não estiver silencioso, envia notificação de início da sincronização
if [ "$SILENT" = false ]; then
    notify-send -t 1500 "i3wm" "Sincronizando e-mails (mbsync)..."
fi

# 2. Despachar a fila local de e-mails de saída se estiver online
if [ "$ONLINE" = true ]; then
    # msmtp-runqueue tenta enviar todos os e-mails na fila (~/.msmtp.queue/)
    msmtp-runqueue >/dev/null 2>&1 || true
    
    # Sincroniza e-mails recebidos (mbsync)
    mbsync -a >/dev/null 2>&1 || true
    
    # Atualiza o índice do Notmuch se instalado
    if command -v notmuch >/dev/null 2>&1; then
        notmuch new >/dev/null 2>&1 || true
    fi
fi

# 3. Forçar o i3blocks a atualizar o contador instantaneamente
pkill -RTMIN+13 i3blocks || true

# 4. Verificar se restaram e-mails na fila de saída (erros de SMTP/autenticação)
PENDING_OUTBOX=$(find ~/.msmtp.queue -name "*.mail" 2>/dev/null | wc -l || echo "0")

if [ "$PENDING_OUTBOX" -gt 0 ]; then
    # Se estiver online e os e-mails continuarem na fila, indica um erro real!
    if [ "$ONLINE" = true ]; then
        # Exibe um alerta chamativo (independente de estar no modo silencioso para não passar batido erro grave!)
        notify-send -u critical -t 5000 "E-mail: Erro de Envio" "Atenção: Existem $PENDING_OUTBOX e-mail(s) pendente(s) na fila de saída que não puderam ser enviados por erro no SMTP!"
    fi
else
    # Se a fila foi esvaziada e não está em modo silencioso, notifica o sucesso
    if [ "$SILENT" = false ] && [ "$ONLINE" = true ]; then
        notify-send -t 1500 "i3wm" "Sincronização de e-mails concluída com sucesso!"
    fi
fi

# Se estiver em modo manual (não silencioso) e offline, avisa o usuário do estado
if [ "$SILENT" = false ] && [ "$ONLINE" = false ]; then
    notify-send -t 2000 "i3wm" "Você está offline. Novos e-mails gravados na fila de saída local."
fi
