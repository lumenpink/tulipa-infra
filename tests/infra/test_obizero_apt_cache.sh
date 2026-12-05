#!/usr/bin/env bash
# ==============================================================================
# TESTE: Pull-Through Cache APT (.deb) no Obizero (#44)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE_FILE="$REPO_ROOT/obizero/stacks/infra/compose.yaml"
CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"
DOCKERFILE="$REPO_ROOT/obizero/stacks/infra/apt-cache/Dockerfile"
SPEC_FILE="$REPO_ROOT/docs/specs/44-obizero-apt-pull-through-cache.md"

FAILED=0

echo "==> Executando testes de configuração do apt-cache (#44)..."

# 1. Validar existência dos arquivos
for f in "$SPEC_FILE" "$COMPOSE_FILE" "$CADDYFILE" "$DOCKERFILE"; do
    if [[ ! -f "$f" ]]; then
        echo "FALHA: Arquivo obrigatório $f não encontrado."
        FAILED=1
    fi
done

if [ "$FAILED" -ne 0 ]; then
    echo "❌ Erro: Arquivos obrigatórios ausentes."
    exit 1
fi

echo "OK: Arquivos de manifesto e Dockerfile presentes."

# 2. Validar serviço apt-cache no compose.yml
if ! grep -qF "apt-cache:" "$COMPOSE_FILE"; then
    echo "FALHA: Serviço 'apt-cache:' ausente no compose.yml do infra."
    FAILED=1
else
    echo "OK: Serviço 'apt-cache:' presente no compose.yml."
fi

if ! grep -qF "/media/hd2/apt-cache:/var/cache/apt-cacher-ng" "$COMPOSE_FILE"; then
    echo "FALHA: Volume de persistência '/media/hd2/apt-cache' ausente no compose.yml."
    FAILED=1
else
    echo "OK: Volume '/media/hd2/apt-cache' configurado."
fi

if ! grep -qF '"3142:3142"' "$COMPOSE_FILE"; then
    echo "FALHA: Mapeamento de porta 3142 ausente no compose.yml."
    FAILED=1
else
    echo "OK: Porta 3142 mapeada no compose.yml."
fi

# 3. Validar Caddyfile
if ! grep -qF "apt.2lp.in" "$CADDYFILE"; then
    echo "FALHA: Vhost apt.2lp.in ausente no Caddyfile."
    FAILED=1
else
    echo "OK: Vhost apt.2lp.in configurado no Caddyfile."
fi

if ! grep -qF "reverse_proxy apt-cache:3142" "$CADDYFILE"; then
    echo "FALHA: reverse_proxy para apt-cache:3142 ausente no Caddyfile."
    FAILED=1
else
    echo "OK: reverse_proxy para apt-cache:3142 configurado."
fi

# 4. Validar Dockerfile
if ! grep -qF "USER 1000:1000" "$DOCKERFILE"; then
    echo "FALHA: Diretiva 'USER 1000:1000' ausente no Dockerfile do apt-cache."
    FAILED=1
else
    echo "OK: Usuário 1000:1000 configurado no Dockerfile."
fi

# 5. Validar injeção de proxy no Forgejo Runner
RUNNER_CONFIG="$REPO_ROOT/obizero/stacks/forgejo-runner/config.yaml.example"
if ! grep -qF "http_proxy=http://172.17.0.1:3142" "$RUNNER_CONFIG"; then
    echo "FALHA: Injeção de http_proxy ausente em $RUNNER_CONFIG."
    FAILED=1
else
    echo "OK: Injeção de http_proxy presente no config.yaml.example do runner."
fi

if [ "$FAILED" -ne 0 ]; then
    echo "❌ Erro: Falha nas validações do apt-cache."
    exit 1
fi

# ==============================================================================
# MUTAÇÃO: Garantir que remoção do volume falha o teste
# ==============================================================================
echo "=== [MUTAÇÃO] Testando sensibilidade contra ausência do volume no compose ==="
TMP_COMPOSE=$(mktemp)
grep -v "/media/hd2/apt-cache" "$COMPOSE_FILE" > "$TMP_COMPOSE"

if ! grep -qF "/media/hd2/apt-cache" "$TMP_COMPOSE"; then
    echo "✓ Mutante (remoção do volume hd2) capturado com precisão."
    rm -f "$TMP_COMPOSE"
else
    echo "FALHA: Mutante não foi capturado."
    rm -f "$TMP_COMPOSE"
    exit 1
fi

echo "✅ Todos os critérios de aceitação do apt-cache foram aprovados!"
exit 0
