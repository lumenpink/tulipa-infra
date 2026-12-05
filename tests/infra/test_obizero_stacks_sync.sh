#!/usr/bin/env bash
# ==============================================================================
# Teste hermético de sincronização de stacks e configs estáticas (Ticket #105)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
STACKS="$REPO_ROOT/obizero/stacks"

echo "=== [TEST] 1. Validando forgejo alinhado com servidor ==="
FORGEJO_COMPOSE=$(ls "$STACKS/forgejo"/compose.y*ml | head -n1)
if ! grep -q "code.forgejo.org/forgejo/forgejo:17.0.0" "$FORGEJO_COMPOSE"; then
    echo "FALHA: $FORGEJO_COMPOSE deve usar forgejo:17.0.0." >&2
    exit 1
fi
if ! grep -q "FORGEJO__webhook__ALLOWED_HOST_LIST=" "$FORGEJO_COMPOSE"; then
    echo "FALHA: $FORGEJO_COMPOSE deve definir FORGEJO__webhook__ALLOWED_HOST_LIST." >&2
    exit 1
fi

echo "=== [TEST] 2. Validando joaju alinhado com servidor ==="
JOAJU_COMPOSE="$STACKS/joaju/compose.yaml"
if ! grep -q "lumenpink/joaju-web:latest" "$JOAJU_COMPOSE"; then
    echo "FALHA: $JOAJU_COMPOSE deve usar lumenpink/joaju-web:latest." >&2
    exit 1
fi
if grep -q "kroki" "$JOAJU_COMPOSE"; then
    echo "FALHA: $JOAJU_COMPOSE não deve conter kroki." >&2
    exit 1
fi

echo "=== [TEST] 3. Validando remoção de voiceprint e compreface ==="
AI_COMPOSE=$(ls "$STACKS/ai"/compose.y*ml | head -n1)
HOME_COMPOSE=$(ls "$STACKS/home"/compose.y*ml | head -n1)
if grep -q "voiceprint:" "$AI_COMPOSE"; then
    echo "FALHA: $AI_COMPOSE ainda contém voiceprint." >&2
    exit 1
fi
if grep -q "compreface:" "$HOME_COMPOSE"; then
    echo "FALHA: $HOME_COMPOSE ainda contém compreface." >&2
    exit 1
fi

echo "=== [TEST] 4. Validando authelia bypass para biruta.lohn.in ==="
AUTHELIA_CFG="$STACKS/auth/static/authelia/configuration.yml"
if ! grep -q "(manifest|icon|sw)" "$AUTHELIA_CFG"; then
    echo "FALHA: $AUTHELIA_CFG não contém regra bypass de manifest|icon|sw para biruta.lohn.in." >&2
    exit 1
fi

echo "=== [TEST] 5. Validando Caddyfile alinhado e sem vocabulário proibido ==="
CADDYFILE="$STACKS/infra/static/caddy/Caddyfile"
if ! grep -q "mocambo\.{\$DOMAIN:lohn\.in}" "$CADDYFILE"; then
    echo "FALHA: $CADDYFILE deve incluir rota mocambo." >&2
    exit 1
fi
if grep -qi "soberan" "$CADDYFILE"; then
    echo "FALHA: $CADDYFILE contém termo de dominação proibido." >&2
    exit 1
fi

echo "=== [TEST] 6. Validando ausência de segredos hardcoded em forgejo-runner e mail ==="
RUNNER_COMPOSE=$(ls "$STACKS/forgejo-runner"/compose.y*ml | head -n1)
MAIL_COMPOSE="$STACKS/mail/compose.yaml"
if grep -q "bHVtZW4" "$RUNNER_COMPOSE"; then
    echo "FALHA: $RUNNER_COMPOSE contém credencial hardcoded." >&2
    exit 1
fi
if grep -q "RELAY_PASSWORD=QFS" "$MAIL_COMPOSE"; then
    echo "FALHA: $MAIL_COMPOSE contém senha hardcoded." >&2
    exit 1
fi

echo "=== [PASS] Todos os testes de sync de stacks passaram ==="
