#!/bin/bash
# Instalador da instância OCI obitwo (Garden Infra & SMTP Store-and-Forward Relay - Baquara)

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "🚀 Iniciando provisionamento da instância OCI: obitwo..."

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

# 4. Gerar .env e subir stacks
BASE_STACKS="$SCRIPT_DIR/stacks"

if [ -d "$BASE_STACKS" ]; then
    find "$BASE_STACKS" -mindepth 1 -maxdepth 1 -type d | while read stack; do
        mkdir -p "$stack/data" "$stack/cache"
        if [ "$(basename "$stack")" = "infra" ]; then
            mkdir -p "$stack/data/fera" "$stack/data/fera-repo"
        fi
        if [ ! -f "$stack/.env" ]; then
            if [ -f "$stack/.env.example" ]; then
                cp "$stack/.env.example" "$stack/.env"
            else
                cat <<EOF > "$stack/.env"
DOMAIN=${DOMAIN:-lohn.in}
RELAY_HOSTNAME=mail-relay.${DOMAIN:-lohn.in}
OBIZERO_TAILSCALE_IP=${OBIZERO_TAILSCALE_IP:-100.69.210.39}
OBIZERO_MAIL_PORT=${OBIZERO_MAIL_PORT:-25}
EOF
            fi
        fi
        if [ -f "$stack/compose.yaml" ] || [ -f "$stack/compose.yml" ]; then
            stack_name=$(basename "$stack")
            echo "🚢 Subindo stack: $stack_name..."
            (cd "$stack" && docker compose up -d --build --remove-orphans)
        fi
    done
fi

echo "✅ Instalação do obitwo concluída com sucesso!"
