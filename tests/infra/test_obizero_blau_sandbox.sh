#!/usr/bin/env bash
# TESTE: Sandbox isolada da Blau no obizero (#133)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE="$REPO_ROOT/obizero/stacks/blau-sandbox/compose.yaml"
DOCKERFILE="$REPO_ROOT/obizero/stacks/blau-sandbox/Dockerfile"
OBIZERO_CONF="$REPO_ROOT/shared/blau-ops/hosts/obizero.conf"
WRAPPER="$REPO_ROOT/shared/blau-ops/blau-ops.sh"
RENDER_SUDOERS="$REPO_ROOT/shared/blau-ops/render-sudoers.sh"

FAILED=0
check() {
    if eval "$2"; then
        echo "OK: $1"
    else
        echo "FALHA: $1"
        FAILED=1
    fi
}

check "Dockerfile usa debian:13-slim (trixie)" "grep -q '^FROM debian:13-slim' '$DOCKERFILE'"
check "Dockerfile instala PHP 8.5 via Sury e tmux sem sudo e sem jq" \
    "grep -q 'php8.5-cli' '$DOCKERFILE' && grep -q 'packages.sury.org/php' '$DOCKERFILE' && grep -q 'tmux' '$DOCKERFILE' && ! grep -q 'sudo' '$DOCKERFILE' && ! grep -q 'jq' '$DOCKERFILE'"
check "Dockerfile usa profile default (rustfmt/clippy) e WORKDIR /home/blau/work" \
    "grep -q 'profile default' '$DOCKERFILE' && grep -q 'WORKDIR /home/blau/work' '$DOCKERFILE'"
check "Dockerfile roda como usuario nao-root (1000:1000)" "grep -q 'USER 1000:1000' '$DOCKERFILE'"

check "compose.yaml usa tag blau-sandbox:0.2.0" "grep -q 'image: blau-sandbox:0.2.0' '$COMPOSE'"
check "compose.yaml define limites de CPU, RAM e pids_limit: 256" \
    "grep -q 'cpus:' '$COMPOSE' && grep -q 'mem_limit:' '$COMPOSE' && grep -q 'pids_limit: 256' '$COMPOSE'"
check "compose.yaml usa volumes nomeados para /home/blau/work" \
    "grep -q 'blau-sandbox-work:/home/blau/work' '$COMPOSE'"
check "compose.yaml nao monta docker.sock" "! grep -q 'docker.sock' '$COMPOSE'"
check "compose.yaml declara healthcheck" "grep -q 'healthcheck:' '$COMPOSE'"

check "obizero.conf inclui blau-sandbox em stacks e containers" \
    "grep -q 'blau-sandbox' '$OBIZERO_CONF'"
check "blau-ops.sh aceita sandbox e sandbox-status em dry-run" \
    "BLAU_OPS_DRY_RUN=1 BLAU_OPS_CONF='$OBIZERO_CONF' BLAU_OPS_LOG=/dev/null SSH_ORIGINAL_COMMAND='sandbox' '$WRAPPER' >/dev/null 2>&1 && BLAU_OPS_DRY_RUN=1 BLAU_OPS_CONF='$OBIZERO_CONF' BLAU_OPS_LOG=/dev/null SSH_ORIGINAL_COMMAND='sandbox-status' '$WRAPPER' >/dev/null 2>&1"
SUDO_OUT="$("$RENDER_SUDOERS" "$OBIZERO_CONF")"
check "sudoers gerado inclui docker exec blau-sandbox sem curingas" \
    "printf '%s\n' '$SUDO_OUT' | grep -q 'docker exec -i blau-sandbox /bin/bash' && ! printf '%s\n' '$SUDO_OUT' | grep -q '\*'"

if [ -f "$COMPOSE" ]; then
    docker compose -f "$COMPOSE" config -q
    echo "OK: sintaxe do compose.yaml da blau-sandbox validada."
fi

exit "$FAILED"
