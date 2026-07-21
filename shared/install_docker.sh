#!/bin/bash
# Shared Docker & NVIDIA Container Toolkit Installer
# Usado por baquara/install_baquara.sh e oci/install_oci.sh

set -e

# Descobrir usuário não-root (ou fallback para admin)
HUMAN_USER=$(id -nu 1000 2>/dev/null || echo "admin")

echo "🐳 Verificando e instalando Docker Engine & Plugins..."

# 1. Remover versões antigas se existirem
apt-get remove -y docker docker-engine docker.io containerd runc >/dev/null 2>&1 || true

# 2. Instalar Docker oficial
if ! command -v docker &> /dev/null; then
    echo "📦 Instalando repositório oficial do Docker..."
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg --yes
    chmod a+r /etc/apt/keyrings/docker.gpg
    
    ARCH=$(dpkg --print-architecture)
    CODENAME=$(lsb_release -cs 2>/dev/null || echo "trixie")
    
    echo "deb [arch=${ARCH} signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian ${CODENAME} stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
    
    apt-get update -qq
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    echo "✅ Docker instalado com sucesso."
else
    echo "✅ Docker já está instalado."
fi

# 3. Adicionar usuário humano ao grupo docker
if id "$HUMAN_USER" &>/dev/null; then
    usermod -aG docker "$HUMAN_USER" 2>/dev/null || true
    echo "👤 Usuário '$HUMAN_USER' adicionado ao grupo docker."
fi

# 4. Verificar GPU NVIDIA e instalar Toolkit se aplicável
if lspci 2>/dev/null | grep -i nvidia >/dev/null 2>&1 || command -v nvidia-smi &>/dev/null; then
    echo "🎮 GPU NVIDIA detectada. Configurando NVIDIA Container Toolkit..."
    if ! dpkg -s nvidia-container-toolkit &> /dev/null; then
        curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg --yes
        curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | \
        sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
        tee /etc/apt/sources.list.d/nvidia-container-toolkit.list
        
        apt-get update -qq
        apt-get install -y nvidia-container-toolkit
        nvidia-ctk runtime configure --runtime=docker || true
        systemctl restart docker || true
        echo "✅ NVIDIA Container Toolkit configurado."
    else
        echo "✅ NVIDIA Container Toolkit já instalado."
    fi
fi
