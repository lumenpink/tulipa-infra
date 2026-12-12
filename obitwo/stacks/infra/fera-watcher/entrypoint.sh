#!/bin/sh
set -eu

REPO_URL="${REPO_URL:-https://gambi.2lp.in/lumen/fera-do-futebol.git}"
REPO_BRANCH="${REPO_BRANCH:-web}"
DIST_SUBDIR="${DIST_SUBDIR:-dist}"
REPO_DIR="${REPO_DIR:-/repo}"
TARGET_DIR="${TARGET_DIR:-/srv/fera}"
CHECK_INTERVAL="${CHECK_INTERVAL:-60}"
HEARTBEAT_FILE="${HEARTBEAT_FILE:-/tmp/watcher.heartbeat}"

log_msg() {
    printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$1"
}

git_repo() {
    git -c "safe.directory=$REPO_DIR" -C "$REPO_DIR" "$@"
}

publish_dist() {
    dist_dir="$REPO_DIR/$DIST_SUBDIR"
    staging_dir="$TARGET_DIR/.staging"

    if [ ! -s "$dist_dir/index.html" ]; then
        log_msg "[ERRO] Build invalido: '$dist_dir/index.html' ausente ou vazio."
        return 1
    fi

    rm -rf "$staging_dir"
    mkdir -p "$staging_dir"

    # Copia apenas arquivos regulares de dist/ para o staging no mesmo filesystem
    for src in "$dist_dir"/*; do
        [ -f "$src" ] || continue
        cp -p "$src" "$staging_dir/"
    done

    # Move assets primeiro e index.html por ultimo para troca atomica no Caddy
    for staged in "$staging_dir"/*; do
        [ -f "$staged" ] || continue
        name="$(basename "$staged")"
        if [ "$name" != "index.html" ]; then
            mv -f "$staged" "$TARGET_DIR/$name"
        fi
    done

    if [ -f "$staging_dir/index.html" ]; then
        mv -f "$staging_dir/index.html" "$TARGET_DIR/index.html"
    fi

    # Remove arquivos obsoletos publicados anteriormente que sairam de dist/
    for published in "$TARGET_DIR"/*; do
        [ -f "$published" ] || continue
        name="$(basename "$published")"
        if [ ! -f "$dist_dir/$name" ]; then
            rm -f "$published"
            log_msg "[INFO] Arquivo obsoleto removido: $name"
        fi
    done

    rmdir "$staging_dir" 2>/dev/null || rm -rf "$staging_dir"
    log_msg "[SUCESSO] Build publicado em $TARGET_DIR ($(git_repo rev-parse --short HEAD))."
}

sync_once() {
    if [ ! -d "$REPO_DIR/.git" ]; then
        log_msg "[INFO] Clonando $REPO_URL (branch: $REPO_BRANCH)..."
        rm -rf "$REPO_DIR/.[!.]*" "$REPO_DIR"/* 2>/dev/null || true
        git clone --depth 1 --branch "$REPO_BRANCH" "$REPO_URL" "$REPO_DIR"
        publish_dist
        touch "$HEARTBEAT_FILE"
        return 0
    fi

    git_repo fetch --depth 1 origin "$REPO_BRANCH"
    local_sha="$(git_repo rev-parse HEAD)"
    remote_sha="$(git_repo rev-parse FETCH_HEAD)"

    if [ "$local_sha" != "$remote_sha" ]; then
        log_msg "[INFO] Novo build detectado ($local_sha -> $remote_sha). Atualizando..."
        git_repo reset --hard FETCH_HEAD >/dev/null
        publish_dist
    elif [ ! -s "$TARGET_DIR/index.html" ]; then
        log_msg "[INFO] Destino vazio; republicando build atual ($local_sha)..."
        publish_dist
    fi

    touch "$HEARTBEAT_FILE"
}

if [ "${1:-}" = "--once" ]; then
    sync_once
    exit $?
fi

trap 'log_msg "[INFO] Encerrando fera_watcher..."; exit 0' INT TERM

log_msg "[INFO] fera_watcher ativo (repo: $REPO_URL, branch: $REPO_BRANCH, intervalo: ${CHECK_INTERVAL}s)"

while true; do
    if ! sync_once; then
        log_msg "[AVISO] Falha no ciclo de sync; nova tentativa em ${CHECK_INTERVAL}s."
    fi
    sleep "$CHECK_INTERVAL" &
    wait $! || true
done
