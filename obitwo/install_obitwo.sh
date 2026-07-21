#!/bin/bash
# Instalador da instância OCI obitwo (Headscale Finder & Stalwart Mail Relay com Caddy Edge)

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "🚀 Iniciando instalação da instância OCI: obitwo..."

# 1. Executar setup base OCI
if [ -f "$SCRIPT_DIR/../shared/setup_base_oci.sh" ]; then
    bash "$SCRIPT_DIR/../shared/setup_base_oci.sh"
fi

# 2. Criar rede Docker public_net
docker network create public_net >/dev/null 2>&1 || true

# 3. Subir stacks (infra, vpn e mail)
BASE_STACKS="$SCRIPT_DIR/stacks"

if [ -d "$BASE_STACKS" ]; then
    find "$BASE_STACKS" -mindepth 1 -maxdepth 1 -type d | while read stack; do
        if [ -f "$stack/compose.yml" ]; then
            stack_name=$(basename "$stack")
            echo "🚢 Subindo stack: $stack_name..."
            (cd "$stack" && docker compose up -d --build)
        fi
    done
fi

echo "✅ Instalação do obitwo concluída!"
