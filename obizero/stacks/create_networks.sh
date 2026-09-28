#!/bin/bash
# Redes Docker do Baquara Homelab

echo "🌐 Criando redes Docker do Baquara..."
docker network create public_net >/dev/null 2>&1 || true
docker network create --internal tunnel_conn >/dev/null 2>&1 || true
docker network create --internal internal_net >/dev/null 2>&1 || true
echo "✅ Redes prontas: public_net, tunnel_conn, internal_net"
