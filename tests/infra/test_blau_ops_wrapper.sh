#!/usr/bin/env bash
# TESTE: Wrapper SSH limitado blau-ops, sudoers sem curingas e drift/sync (#123)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BLAU_DIR="$REPO_ROOT/shared/blau-ops"
WRAPPER="$BLAU_DIR/blau-ops.sh"
RENDER_SUDOERS="$BLAU_DIR/render-sudoers.sh"
PROVISION="$BLAU_DIR/provision-blau-ops.sh"

FAILED=0
check() {
    if eval "$2"; then
        echo "OK: $1"
    else
        echo "FALHA: $1"
        FAILED=1
    fi
}

check "blau-ops.sh existe e e executavel" "test -x '$WRAPPER'"
check "render-sudoers.sh existe e e executavel" "test -x '$RENDER_SUDOERS'"
check "provision-blau-ops.sh existe e e executavel" "test -x '$PROVISION'"
for h in obizero obione obitwo; do
    check "config de host $h.conf existe" "test -f '$BLAU_DIR/hosts/$h.conf'"
done

if [ -x "$PROVISION" ]; then
    check "provisioner usa restricao Tailscale e command=" \
        "grep -q 'no-port-forwarding.*from=.*100\\.64\\.0\\.0/10.*command=.*blau-ops' '$PROVISION'"
    check "provisioner valida visudo -c e sshd -t" \
        "grep -q 'visudo -c' '$PROVISION' && grep -q 'sshd -t' '$PROVISION'"
    check "provisioner contem chave Ed25519 da Blau" \
        "grep -q 'AAAAC3NzaC1lZDI1NTE5AAAAID1imYI5MgboLD4QLbPXwuT/t2IJNDZcu1wbnkQmFxn4' '$PROVISION'"
fi

if [ -x "$RENDER_SUDOERS" ]; then
    for h in obizero obione obitwo; do
        SUDO_OUT="$("$RENDER_SUDOERS" "$BLAU_DIR/hosts/$h.conf" 2>/dev/null || true)"
        check "sudoers de $h nao contem curinga '*'" "test -n '$SUDO_OUT' && ! printf '%s\n' '$SUDO_OUT' | grep -q '\*'"
        check "sudoers de $h usa NOPASSWD explicito" "printf '%s\n' '$SUDO_OUT' | grep -q 'blau ALL=(root) NOPASSWD:'"
    done
fi

if [ -x "$WRAPPER" ]; then
    TMP_ROOT="$(mktemp -d)"
    trap 'rm -rf "$TMP_ROOT"' EXIT
    LOG_FILE="$TMP_ROOT/blau-ops.log"

    run_cmd() {
        local host="$1"
        local cmd="$2"
        BLAU_OPS_DRY_RUN=1 \
        BLAU_OPS_CONF="$BLAU_DIR/hosts/$host.conf" \
        BLAU_OPS_LOG="$LOG_FILE" \
        SSH_ORIGINAL_COMMAND="$cmd" \
        "$WRAPPER" >/dev/null 2>&1
    }

    # Nivel 0
    check "nivel 0 status aceito" "run_cmd obitwo 'status'"
    check "nivel 0 clogs valido aceito" "run_cmd obitwo 'clogs caddy_edge 50'"
    check "nivel 0 stack valido aceito" "run_cmd obitwo 'stack blog'"

    # Metacaracteres e shell livre recusados
    check "rejeita comando vazio (shell interativo)" "! run_cmd obitwo ''"
    check "rejeita ponto-e-virgula" "! run_cmd obitwo 'status; id'"
    check "rejeita pipe" "! run_cmd obitwo 'status | cat'"
    check "rejeita subshell" "! run_cmd obitwo 'clogs \$(id)'"
    check "rejeita bash" "! run_cmd obitwo 'bash'"
    check "rejeita cat /etc/shadow" "! run_cmd obitwo 'cat /etc/shadow'"

    # Fora da allowlist recusado
    check "rejeita restart ssh" "! run_cmd obitwo 'restart ssh'"
    check "rejeita restart tailscaled" "! run_cmd obitwo 'restart tailscaled'"
    check "rejeita container desconhecido" "! run_cmd obitwo 'restart hack_me'"
    check "rejeita stack desconhecida" "! run_cmd obitwo 'stack-update unknown'"

    # Nivel 1 vs Nivel 2 (--approved)
    check "nivel 1 restart container aceito sem --approved" "run_cmd obitwo 'restart fera_watcher'"
    check "nivel 1 stack-update blog aceito sem --approved" "run_cmd obitwo 'stack-update blog'"
    check "nivel 2 restart docker recusado sem --approved" "! run_cmd obitwo 'restart docker'"
    check "nivel 2 restart docker aceito com --approved" "run_cmd obitwo 'restart docker --approved'"
    check "nivel 2 stack-update infra recusado sem --approved" "! run_cmd obitwo 'stack-update infra'"
    check "nivel 2 stack-update infra aceito com --approved" "run_cmd obitwo 'stack-update infra --approved'"
    check "nivel 2 apt-install valido aceito com --approved" "run_cmd obitwo 'apt-install htop --approved'"
    check "nivel 2 apt-install rejeita flags extras" "! run_cmd obitwo 'apt-install -o=evil htop --approved'"

    # Teste real de drift e guarda de sync em checkout temporario
    REPO_SIM="$TMP_ROOT/repo"
    STACKS_SIM="$TMP_ROOT/stacks"
    mkdir -p "$REPO_SIM/obitwo/stacks/blog" "$STACKS_SIM/blog/data"
    (
        cd "$REPO_SIM"
        git init -b main >/dev/null 2>&1
        git config user.name "Test"
        git config user.email "test@example.com"
        echo "services: {}" > obitwo/stacks/blog/compose.yaml
        echo "*.pem" > .gitignore
        git add .
        git commit -m "init" >/dev/null 2>&1
    )
    echo "services: {}" > "$STACKS_SIM/blog/compose.yaml"
    echo "SECRET=1" > "$STACKS_SIM/blog/.env"
    echo "runtime" > "$STACKS_SIM/blog/data/db.sqlite"
    echo "pem" > "$STACKS_SIM/blog/oidc_key.pem"
    echo "stale" > "$STACKS_SIM/blog/compose.yml"

    CONF_SIM="$TMP_ROOT/sim.conf"
    cat > "$CONF_SIM" <<EOF
NODE_NAME=obitwo
STACKS_USER=ubuntu
CHECKOUT_DIR=$REPO_SIM
STACKS_DIR=$STACKS_SIM
SYNC_MODE=copy
ALLOWED_UNITS=docker
CRITICAL_UNITS=docker
ALLOWED_CONTAINERS=caddy_edge
ALLOWED_STACKS=blog
CRITICAL_STACKS=
EOF

    DRIFT_OUT="$(BLAU_OPS_CONF="$CONF_SIM" BLAU_OPS_LOG="$LOG_FILE" SSH_ORIGINAL_COMMAND="drift" "$WRAPPER" 2>&1 || true)"
    check "drift ignora .env, data/ e .gitignore (*.pem) e detecta extra compose.yml" \
        "printf '%s\n' '$DRIFT_OUT' | grep -q 'compose.yml' && ! printf '%s\n' '$DRIFT_OUT' | grep -q '.env' && ! printf '%s\n' '$DRIFT_OUT' | grep -q 'db.sqlite' && ! printf '%s\n' '$DRIFT_OUT' | grep -q 'oidc_key.pem'"

    # Checkout em branch nao-main deve recusar sync
    (cd "$REPO_SIM" && git checkout -b feat/test >/dev/null 2>&1)
    check "sync recusa checkout fora da branch main" \
        "! BLAU_OPS_CONF='$CONF_SIM' BLAU_OPS_LOG='$LOG_FILE' SSH_ORIGINAL_COMMAND='sync' '$WRAPPER' >/dev/null 2>&1"
fi

exit "$FAILED"
