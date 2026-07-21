#!/bin/bash
# Shared Base Containers Setup (Dockge)
# Usado por baquara, obione e obitwo

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "🚀 Configurando inicializador base do Dockge..."

# 1. Criar rede Docker public_net se não existir
docker network create public_net >/dev/null 2>&1 || true

# 2. Subir o Dockge (Acesso interno via Caddy na public_net)
if ! docker ps | grep -q dockge; then
    echo "🛠️ Subindo container do Dockge..."
    docker run -d \
      --name dockge \
      --restart=always \
      --network public_net \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -v "$PARENT_DIR/data/dockge":/app/data \
      -v "$PARENT_DIR":/app/stacks \
      -e DOCKGE_STACKS_DIR=/app/stacks \
      louislam/dockge:latest || true
fi

echo "✅ Setup base do Dockge concluído!"
