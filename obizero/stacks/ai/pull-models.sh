#!/usr/bin/env bash
# Baquara AI - Download e garantia dos modelos do Ollama na GPU
# Executado no nó obizero (baquara homelab)
set -euo pipefail

echo "==> [Baquara AI] Garantindo modelos no Ollama..."
docker exec ollama ollama pull llama3.2:3b
docker exec ollama ollama pull moondream
docker exec ollama ollama pull nomic-embed-text

echo "==> [Baquara AI] Modelos instalados com sucesso na GPU:"
docker exec ollama ollama list
