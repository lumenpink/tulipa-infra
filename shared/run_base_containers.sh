#!/bin/bash
# Shared Base Setup (Rede Docker public_net)
# Usado por obizero, obione e obitwo

set -e

echo "🚀 Configurando infraestrutura base compartilhada..."

# 1. Criar rede Docker public_net se não existir
docker network create public_net >/dev/null 2>&1 || true

echo "✅ Setup base compartilhado concluído!"
