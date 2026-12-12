#!/usr/bin/env bash
# TESTE: Watcher de publicacao continua do Fera do Futebol no obitwo (#121)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE="$REPO_ROOT/obitwo/stacks/infra/compose.yaml"
WATCHER_DIR="$REPO_ROOT/obitwo/stacks/infra/fera-watcher"
DOCKERFILE="$WATCHER_DIR/Dockerfile"
ENTRYPOINT="$WATCHER_DIR/entrypoint.sh"
STATIC_FERA="$REPO_ROOT/obitwo/stacks/infra/static/fera"

FAILED=0
check() {
    if eval "$2"; then
        echo "OK: $1"
    else
        echo "FALHA: $1"
        FAILED=1
    fi
}

# --- Verificacoes estaticas de stack e conformidade GOST ---
check "Dockerfile do fera-watcher existe" "test -f '$DOCKERFILE'"
check "Dockerfile roda como 1000:1000" "grep -q 'USER 1000:1000' '$DOCKERFILE'"
check "entrypoint.sh existe e e executavel" "test -x '$ENTRYPOINT'"
check "compose.yml define servico fera_watcher" "grep -q '^  fera_watcher:' '$COMPOSE'"
check "fera_watcher usa usuario 1000:1000" "grep -q 'user:.*1000.*1000' '$COMPOSE'"
check "fera_watcher declara healthcheck" "grep -q 'healthcheck:' '$COMPOSE'"
check "fera_watcher monta ./data/fera:/srv/fera" "grep -q './data/fera:/srv/fera' '$COMPOSE'"
check "fera_watcher monta ./data/fera-repo:/repo" "grep -q './data/fera-repo:/repo' '$COMPOSE'"
check "caddy_edge monta ./data/fera:/srv/fera:ro" "grep -q './data/fera:/srv/fera:ro' '$COMPOSE'"
check "binarios antigos removidos de static/fera" "test ! -e '$STATIC_FERA/fera-app.wasm' && test ! -e '$STATIC_FERA/index.html'"

# --- Testes comportamentais do entrypoint.sh --once ---
if [ -x "$ENTRYPOINT" ]; then
    TMP_ROOT="$(mktemp -d)"
    trap 'rm -rf "$TMP_ROOT"' EXIT

    BARE_REPO="$TMP_ROOT/remote.git"
    WORK_REPO="$TMP_ROOT/work"
    CLONE_DIR="$TMP_ROOT/repo"
    TARGET_DIR="$TMP_ROOT/srv-fera"
    HEARTBEAT_FILE="$TMP_ROOT/watcher.heartbeat"

    git init --bare -b web "$BARE_REPO" >/dev/null 2>&1
    git clone "$BARE_REPO" "$WORK_REPO" >/dev/null 2>&1
    (
        cd "$WORK_REPO"
        git config user.name "Test"
        git config user.email "test@example.com"
        git checkout -b web >/dev/null 2>&1 || true
        mkdir -p dist
        echo "<html>v1</html>" > dist/index.html
        echo "wasm-v1" > dist/fera-app.wasm
        echo "stale-v1" > dist/obsolete.js
        git add .
        git commit -m "build v1" >/dev/null 2>&1
        git push -u origin web >/dev/null 2>&1
    )

    mkdir -p "$CLONE_DIR" "$TARGET_DIR"

    export REPO_URL="$BARE_REPO"
    export REPO_BRANCH="web"
    export DIST_SUBDIR="dist"
    export REPO_DIR="$CLONE_DIR"
    export TARGET_DIR="$TARGET_DIR"
    export HEARTBEAT_FILE="$HEARTBEAT_FILE"

    # 1. Primeiro sync (clone + publicacao)
    check "sync inicial publica dist/ e gera heartbeat" \
        "'$ENTRYPOINT' --once && grep -q 'v1' '$TARGET_DIR/index.html' && test -f '$TARGET_DIR/fera-app.wasm' && test -f '$HEARTBEAT_FILE' && test ! -e '$TARGET_DIR/.staging'"

    # 2. Idempotencia sem novo commit
    INODE_BEFORE="$(stat -c '%i' "$TARGET_DIR/fera-app.wasm" 2>/dev/null || echo 0)"
    check "reexecucao sem novo commit nao reescreve arquivos" \
        "'$ENTRYPOINT' --once && test \"\$(stat -c '%i' '$TARGET_DIR/fera-app.wasm')\" = '$INODE_BEFORE'"

    # 3. Novo commit atualiza arquivos e remove obsoletos
    (
        cd "$WORK_REPO"
        echo "<html>v2</html>" > dist/index.html
        echo "wasm-v2" > dist/fera-app.wasm
        rm -f dist/obsolete.js
        git add -A
        git commit -m "build v2" >/dev/null 2>&1
        git push origin web >/dev/null 2>&1
    )
    check "novo commit atualiza arquivos e remove obsoletos" \
        "'$ENTRYPOINT' --once && grep -q 'v2' '$TARGET_DIR/index.html' && grep -q 'wasm-v2' '$TARGET_DIR/fera-app.wasm' && test ! -e '$TARGET_DIR/obsolete.js'"

    # 4. Commit sem dist/index.html nao apaga build anterior
    (
        cd "$WORK_REPO"
        rm -f dist/index.html
        git add -A
        git commit -m "broken build" >/dev/null 2>&1
        git push origin web >/dev/null 2>&1
    )
    check "build sem index.html falha sem apagar build valido" \
        "! '$ENTRYPOINT' --once && grep -q 'v2' '$TARGET_DIR/index.html'"
else
    echo "INFO: testes comportamentais pulados ate entrypoint.sh existir (fase Red)."
fi

exit "$FAILED"
