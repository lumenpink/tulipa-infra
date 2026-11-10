#!/usr/bin/env bash
# Script para iniciar os serviços locais no tablet (Termux)

echo "=== Iniciando Serviços no Tablet (Termux) ==="

# 1. Iniciar SSH (sshd)
if ! pgrep -x "sshd" > /dev/null; then
    echo "[+] Iniciando servidor SSH (sshd)..."
    sshd
else
    echo "[*] Servidor SSH já está rodando."
fi

# 2. Iniciar Cron Daemon (crond)
if ! pgrep -x "crond" > /dev/null && ! pgrep -x "cron" > /dev/null; then
    echo "[+] Iniciando daemon do Cron (crond)..."
    crond
else
    echo "[*] Daemon do Cron já está rodando."
fi

# 3. Iniciar msmtpd (SMTP local)
if ! pgrep -x "msmtpd" > /dev/null; then
    echo "[+] Iniciando servidor SMTP local (msmtpd)..."
    # No Termux nativo, portas abaixo de 1024 exigem root.
    # Se rodar como root, escuta na porta 25. Caso contrário, porta 10025.
    if [ "$(id -u)" -eq 0 ]; then
        msmtpd --port=25 --command="msmtpq -f %F --" &
    else
        msmtpd --port=10025 --command="msmtpq -f %F --" &
    fi
else
    echo "[*] msmtpd já está rodando."
fi

echo "=== Todos os serviços iniciados! ==="
