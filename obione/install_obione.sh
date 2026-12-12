#!/bin/bash
# Instalador da instância OCI obione (Web Edge Proxy & Blog - Homelab-in-a-Box)

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "🚀 Iniciando instalação da instância OCI: obione..."

# 1. Executar setup base OCI
if [ -f "$SCRIPT_DIR/../shared/setup_base_oci.sh" ]; then
    bash "$SCRIPT_DIR/../shared/setup_base_oci.sh"
fi

# 2. Executar setup base de containers compartilhados
if [ -f "$SCRIPT_DIR/../shared/run_base_containers.sh" ]; then
    bash "$SCRIPT_DIR/../shared/run_base_containers.sh"
fi

# 3. Criar rede Docker public_net
docker network create public_net >/dev/null 2>&1 || true

# 4. Detectar IP Tailscale, gerar .env e subir stacks
TAILSCALE_IP=$(tailscale ip -4 2>/dev/null || echo "100.124.111.43")
BASE_STACKS="$SCRIPT_DIR/stacks"

if [ -d "$BASE_STACKS" ]; then
    find "$BASE_STACKS" -mindepth 1 -maxdepth 1 -type d | while read stack; do
        mkdir -p "$stack/data" "$stack/cache"
        if [ ! -f "$stack/.env" ]; then
            cat <<EOF > "$stack/.env"
DOMAIN=${DOMAIN:-lohn.in}
BAQUARA_VPN_IP=${BAQUARA_VPN_IP:-100.64.0.10}
TAILSCALE_IP=${TAILSCALE_IP}
EOF
        else
            if ! grep -q "^TAILSCALE_IP=" "$stack/.env"; then
                echo "TAILSCALE_IP=${TAILSCALE_IP}" >> "$stack/.env"
            fi
        fi
        if [ -f "$stack/compose.yaml" ]; then
            stack_name=$(basename "$stack")
            echo "🚢 Subindo stack: $stack_name..."
            (cd "$stack" && docker compose up -d --build --remove-orphans)
        fi
    done
fi

echo "✅ Instalação do obione concluída com sucesso!"
