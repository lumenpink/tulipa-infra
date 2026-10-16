#!/usr/bin/env bash
# ==============================================================================
# Script de Migração do Repositório Baquara para o Codeberg (#21)
# ==============================================================================
set -euo pipefail

DRY_RUN=true
if [[ "${1:-}" == "--execute" ]]; then
    DRY_RUN=false
fi

GH_REPO="lumenpink/baquara"
CODEBERG_REPO="baquara-infra"
CODEBERG_OWNER="lumenpink"
CODEBERG_API="https://codeberg.org/api/v1"

echo "==> Preparando migração de $GH_REPO -> Codeberg ($CODEBERG_OWNER/$CODEBERG_REPO)..."

# 1. Obter Token do GitHub
if ! command -v gh >/dev/null 2>&1; then
    echo "ERRO: Ferramenta 'gh' CLI não encontrada."
    exit 1
fi
GH_TOKEN=$(gh auth token)
if [[ -z "$GH_TOKEN" ]]; then
    echo "ERRO: Token do GitHub não encontrado. Execute 'gh auth login'."
    exit 1
fi

# 2. Obter Token do Codeberg via tea
TEA_CONFIG="$HOME/.config/tea/config.yml"
if [[ ! -f "$TEA_CONFIG" ]]; then
    echo "ERRO: Arquivo de configuração do tea ($TEA_CONFIG) não encontrado."
    exit 1
fi

CODEBERG_TOKEN=$(awk '/name: codeberg/{flag=1} flag && /token:/{print $2; exit}' "$TEA_CONFIG")
if [[ -z "$CODEBERG_TOKEN" ]]; then
    echo "ERRO: Token do Codeberg não encontrado no tea config."
    exit 1
fi

# 3. Montar Payload JSON de Migração
PAYLOAD=$(cat <<EOF
{
  "clone_addr": "https://github.com/${GH_REPO}.git",
  "auth_token": "${GH_TOKEN}",
  "service": "github",
  "repo_name": "${CODEBERG_REPO}",
  "repo_owner": "${CODEBERG_OWNER}",
  "private": true,
  "mirror": false,
  "issues": true,
  "pull_requests": true,
  "milestones": true,
  "labels": true,
  "releases": true,
  "wiki": true,
  "description": "Repositório canônico e declarativo de infraestrutura do cluster Baquara Homelab"
}
EOF
)

if [[ "$DRY_RUN" == true ]]; then
    echo "OK: Modo DRY-RUN ativado. Payload validado com sucesso:"
    echo "$PAYLOAD" | sed 's/"auth_token": "[^"]*"/"auth_token": "ghp_***MASKED***"/'
    echo "Para executar a migração real na API do Codeberg, passe o parâmetro --execute."
    exit 0
fi

echo "==> Executando chamada à API do Codeberg ($CODEBERG_API/repos/migrate)..."
HTTP_RESPONSE=$(curl -s -w "\n%{http_code}" \
    -X POST "$CODEBERG_API/repos/migrate" \
    -H "Accept: application/json" \
    -H "Content-Type: application/json" \
    -H "Authorization: token ${CODEBERG_TOKEN}" \
    -d "$PAYLOAD")

HTTP_STATUS=$(echo "$HTTP_RESPONSE" | tail -n 1)
RESPONSE_BODY=$(echo "$HTTP_RESPONSE" | sed '$d')

if [[ "$HTTP_STATUS" == "201" ]]; then
    echo "SUCESSO: Repositório migrado com sucesso para o Codeberg (HTTP 201 Created)!"
    echo "$RESPONSE_BODY"
    exit 0
else
    echo "FALHA: API do Codeberg retornou HTTP $HTTP_STATUS:"
    echo "$RESPONSE_BODY"
    exit 1
fi
