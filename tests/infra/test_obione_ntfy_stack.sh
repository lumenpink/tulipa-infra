#!/usr/bin/env bash
# ==============================================================================
# TESTE: Stack ntfy no obione, vhost ntfy.2lp.in e allowlist blau-ops (#141)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE="$REPO_ROOT/obione/stacks/ntfy/compose.yaml"
ENV_EX="$REPO_ROOT/obione/stacks/ntfy/.env.example"
CADDYFILE="$REPO_ROOT/obione/stacks/infra/static/caddy/Caddyfile"
OBIONE_CONF="$REPO_ROOT/shared/blau-ops/hosts/obione.conf"

FAILED=0

validate_compose_text() {
  local content="$1"

  if ! echo "$content" | grep -qE '^[[:space:]]+ntfy:$'; then
    echo "FALHA: Servico 'ntfy:' ausente no compose."
    return 1
  fi

  if ! echo "$content" | grep -qE 'image:[[:space:]]*binwiederhier/ntfy:' || echo "$content" | grep -q ':latest'; then
    echo "FALHA: Imagem do ntfy deve usar tag versionada (sem :latest)."
    return 1
  fi

  if ! echo "$content" | grep -qE 'user:[[:space:]]*"\$\{APP_UID:-1001\}:\$\{APP_GID:-1001\}"'; then
    echo "FALHA: Container deve rodar como usuario nao-root (APP_UID/APP_GID)."
    return 1
  fi

  if echo "$content" | grep -qiE 'PASSWORD|SECRET|TOKEN'; then
    echo "FALHA: Segredo/token/senha hardcoded nao permitido no compose.yaml."
    return 1
  fi

  if ! echo "$content" | grep -q 'NTFY_AUTH_DEFAULT_ACCESS=deny-all'; then
    echo "FALHA: NTFY_AUTH_DEFAULT_ACCESS=deny-all obrigatorio."
    return 1
  fi

  if ! echo "$content" | grep -q 'NTFY_AUTH_FILE=/data/user.db'; then
    echo "FALHA: NTFY_AUTH_FILE=/data/user.db obrigatorio."
    return 1
  fi

  if ! echo "$content" | grep -q 'NTFY_BEHIND_PROXY=true'; then
    echo "FALHA: NTFY_BEHIND_PROXY=true obrigatorio."
    return 1
  fi

  if ! echo "$content" | grep -q './data:/data' || ! echo "$content" | grep -q './cache:/cache'; then
    echo "FALHA: Volumes ./data:/data e ./cache:/cache obrigatorios."
    return 1
  fi

  if ! echo "$content" | grep -qE '^[[:space:]]+healthcheck:' || ! echo "$content" | grep -q '/v1/health'; then
    echo "FALHA: Healthcheck em /v1/health obrigatorio."
    return 1
  fi

  if ! echo "$content" | grep -q 'public_net'; then
    echo "FALHA: Rede public_net obrigatoria."
    return 1
  fi

  return 0
}

extract_ntfy_caddy_block() {
  local file="$1"
  awk '/^ntfy\.2lp\.in[[:space:]]*\{/{flag=1} flag; /^\}/{if(flag) exit}' "$file"
}

echo "==> Executando testes da stack ntfy no obione (#141)..."

if [[ ! -f "$COMPOSE" ]]; then
  echo "FALHA: $COMPOSE nao encontrado."
  FAILED=1
else
  COMPOSE_TXT="$(cat "$COMPOSE")"
  if validate_compose_text "$COMPOSE_TXT"; then
    echo "OK: compose.yaml do ntfy atende todos os requisitos."
  else
    FAILED=1
  fi

  if docker compose -f "$COMPOSE" config -q >/dev/null 2>&1; then
    echo "OK: sintaxe do compose.yaml validada pelo docker compose."
  else
    echo "FALHA: docker compose config rejeitou $COMPOSE."
    FAILED=1
  fi
fi

if [[ -f "$ENV_EX" ]] && grep -q '^NTFY_VERSION=v' "$ENV_EX" && grep -q '^NTFY_DOMAIN=ntfy\.2lp\.in$' "$ENV_EX"; then
  echo "OK: .env.example documenta NTFY_VERSION e NTFY_DOMAIN."
else
  echo "FALHA: .env.example ausente ou incompleto."
  FAILED=1
fi

NTFY_CADDY="$(extract_ntfy_caddy_block "$CADDYFILE")"
if [[ -n "$NTFY_CADDY" ]] && echo "$NTFY_CADDY" | grep -qE '^[[:space:]]+reverse_proxy[[:space:]]+ntfy:8080$'; then
  echo "OK: Caddyfile do obione declara ntfy.2lp.in -> ntfy:8080."
else
  echo "FALHA: Bloco ntfy.2lp.in -> reverse_proxy ntfy:8080 ausente no Caddyfile do obione."
  FAILED=1
fi

if grep -Eq '^ALLOWED_CONTAINERS=.*\bntfy\b' "$OBIONE_CONF" && grep -Eq '^ALLOWED_STACKS=.*\bntfy\b' "$OBIONE_CONF"; then
  echo "OK: obione.conf inclui ntfy em ALLOWED_CONTAINERS e ALLOWED_STACKS."
else
  echo "FALHA: obione.conf deve incluir ntfy em ALLOWED_CONTAINERS e ALLOWED_STACKS."
  FAILED=1
fi

if [[ -f "$COMPOSE" ]]; then
  echo "==> Executando testes de mutacao..."
  MUT1="${COMPOSE_TXT/NTFY_AUTH_DEFAULT_ACCESS=deny-all/NTFY_AUTH_DEFAULT_ACCESS=read-write}"
  if validate_compose_text "$MUT1" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 1: Acesso anonimo liberado nao foi detectado."
    FAILED=1
  else
    echo "OK: Mutante 1 (deny-all removido) detectado."
  fi

  MUT2="$(echo "$COMPOSE_TXT" | sed 's/binwiederhier\/ntfy:[^[:space:]]*/binwiederhier\/ntfy:latest/')"
  if validate_compose_text "$MUT2" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 2: Tag :latest nao foi detectada."
    FAILED=1
  else
    echo "OK: Mutante 2 (:latest reintroduzido) detectado."
  fi

  MUT3="$(echo "$COMPOSE_TXT" | grep -v 'user:')"
  if validate_compose_text "$MUT3" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 3: Remocao de user nao-root nao foi detectada."
    FAILED=1
  else
    echo "OK: Mutante 3 (remocao de user nao-root) detectado."
  fi
fi

exit "$FAILED"
