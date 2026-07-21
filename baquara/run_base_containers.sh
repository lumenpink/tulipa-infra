#!/bin/bash

# --- Configurações de Pastas ---
STACKS_DIR="/data/stacks"
DOCKGE_DATA="/data/dockge"

echo "🚀 Iniciando setup do Homelab para a Lumen..."

# 1. Criar os diretórios na raiz /data
echo "📂 Criando pastas em /data..."
sudo mkdir -p "$STACKS_DIR"
sudo mkdir -p "$DOCKGE_DATA"

# Ajustar permissões
sudo chown -R $USER:$USER /data/stacks
sudo chown -R $USER:$USER /data/dockge

# 2. Criar rede Docker do Proxy se não existir
docker network create public_net >/dev/null 2>&1 || true

# 3. Verificar e criar volume de dados do Portainer
if [ "$(docker volume ls -q -f name=portainer_data)" ]; then
    echo "✅ Volume 'portainer_data' já existe."
else
    echo "📦 Criando volume 'portainer_data'..."
    docker volume create portainer_data
fi

# 4. Subir o Portainer (Acesso interno via Caddy na public_net)
echo "🚢 Subindo Portainer..."
docker run -d \
  --name portainer \
  --restart=always \
  --network public_net \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v portainer_data:/data \
  portainer/portainer-ce:latest

# 5. Subir o Dockge (Acesso interno via Caddy na public_net)
echo "🛠️ Subindo Dockge..."
docker run -d \
  --name dockge \
  --restart=always \
  --network public_net \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$DOCKGE_DATA":/app/data \
  -v "$STACKS_DIR":/data/stacks \
  -e DOCKGE_STACKS_DIR=/data/stacks \
  louislam/dockge:latest

echo "---"
echo "✨ Instalação concluída!"
echo "📂 Stacks: $STACKS_DIR"
echo "🔒 Portainer e Dockge prontos e protegidos na rede internal/public_net!"
