#!/bin/bash
# Setup Base para instâncias OCI (obione e obitwo)

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "🚀 Iniciando configuração Base OCI..."

# 1. Criar Swap de 2GB (Evita OOM em instâncias com pouca RAM)
if [ ! -f /swapfile ]; then
    echo "📦 Criando arquivo de Swap de 2GB..."
    sudo fallocate -l 2G /swapfile || sudo dd if=/dev/zero of=/swapfile bs=1M count=2048
    sudo chmod 600 /swapfile
    sudo mkswap /swapfile
    sudo swapon /swapfile
    echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
fi

# 2. Limpeza profunda
echo "🧹 Limpando snapd e atualizando sistema..."
sudo apt purge -y snapd >/dev/null 2>&1 || true
sudo apt autoremove --purge -y >/dev/null 2>&1 || true
sudo apt update -qq && sudo apt upgrade -y -qq

# 3. Ferramentas de terminal
sudo apt install -y curl wget apt-transport-https micro byobu ncurses-term iputils-ping net-tools >/dev/null

# 4. Instalar Docker via script compartilhado
if [ -f "$SCRIPT_DIR/install_docker.sh" ]; then
    sudo bash "$SCRIPT_DIR/install_docker.sh"
fi

# 5. Instalar Tailscale / Client VPN
if ! command -v tailscale &>/dev/null; then
    echo "🔒 Instalando Tailscale..."
    curl -fsSL https://tailscale.com/install.sh | sh
fi

# 6. Ativar IP Forwarding e correção de UDP GRO
echo 'net.ipv4.ip_forward = 1' | sudo tee /etc/sysctl.d/99-tailscale.conf >/dev/null
echo 'net.ipv6.conf.all.forwarding = 1' | sudo tee -a /etc/sysctl.d/99-tailscale.conf >/dev/null
sudo sysctl -p /etc/sysctl.d/99-tailscale.conf >/dev/null

printf '#!/bin/sh\n\nethtool -K $(ip -o route get 8.8.8.8 | cut -f 5 -d " ") rx-udp-gro-forwarding on rx-gro-list off\n' | sudo tee /etc/network/if-up.d/50-tailscale >/dev/null
sudo chmod 755 /etc/network/if-up.d/50-tailscale
sudo /etc/network/if-up.d/50-tailscale >/dev/null 2>&1 || true

echo "✅ Base OCI configurada com sucesso!"
