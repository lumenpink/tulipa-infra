#!/usr/bin/env bash
# ==============================================================================
# samba-webp-to-jpg.sh - Hook inotify para share Samba toJPG (Ticket #102)
# Converte .webp (1o frame, qualidade 90) para .jpg, aplica detox em tudo via
# .tmp isolado no mesmo filesystem e resolve colisoes com sufixo _01, _02...
# ==============================================================================
set -euo pipefail

WATCH_DIR="${WATCH_DIR:-/media/hd2/toJPG}"
JPG_QUALITY="${JPG_QUALITY:-90}"
TMP_BASE="$WATCH_DIR/.tmp"
LOG_TAG="samba-webp-to-jpg"

log_msg() {
    if command -v logger >/dev/null 2>&1; then
        logger -t "$LOG_TAG" "$1" || true
    fi
}

# Resolve nome final em WATCH_DIR sem sobrescrever arquivos existentes (_01, _02...)
resolve_dest_path() {
    local filename="$1"
    local candidate="$WATCH_DIR/$filename"

    if [ ! -e "$candidate" ]; then
        printf '%s\n' "$candidate"
        return 0
    fi

    local stem="$filename"
    local ext=""
    if [[ "$filename" == *.* ]] && [[ "$filename" != .* ]]; then
        stem="${filename%.*}"
        ext=".${filename##*.}"
    fi

    local idx=1
    while true; do
        candidate=$(printf '%s/%s_%02d%s' "$WATCH_DIR" "$stem" "$idx" "$ext")
        if [ ! -e "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
        idx=$((idx + 1))
    done
}

# Higieniza o arquivo ja isolado em work_dir e move atomicamente para WATCH_DIR
detox_and_publish() {
    local work_dir="$1"
    detox "$work_dir"/* >/dev/null 2>&1 || true

    local files=()
    shopt -s nullglob
    files=("$work_dir"/*)
    shopt -u nullglob

    if [ "${#files[@]}" -ne 1 ]; then
        log_msg "ERRO: Esperado 1 arquivo em $work_dir após detox, encontrado ${#files[@]}."
        return 1
    fi

    local clean_file="${files[0]}"
    local clean_name
    clean_name="$(basename "$clean_file")"
    local dest_path
    dest_path="$(resolve_dest_path "$clean_name")"

    mv -f "$clean_file" "$dest_path"
}

process_file() {
    local file="$1"
    [ -f "$file" ] || return 0

    local base
    base="$(basename "$file")"
    # Ignora arquivos ocultos e área temporária
    [[ "$base" == .* ]] && return 0

    mkdir -p "$TMP_BASE"
    local work_dir
    work_dir="$(mktemp -d "$TMP_BASE/work.XXXXXX")"
    trap 'rmdir "$work_dir" 2>/dev/null || true' RETURN

    if [[ "${base,,}" == *.webp ]]; then
        local stem="${base%.*}"
        local work_jpg="$work_dir/${stem}.jpg"
        # [0] garante extração apenas do 1º frame em WebP animado
        if magick "${file}[0]" -quality "$JPG_QUALITY" "jpg:$work_jpg"; then
            if detox_and_publish "$work_dir"; then
                rm -f "$file"
            fi
        else
            rm -f "$work_jpg"
            log_msg "ERRO: Falha ao converter $file para JPG."
            return 1
        fi
    else
        mv -f "$file" "$work_dir/$base"
        detox_and_publish "$work_dir"
    fi
}

if [ "${1:-}" = "--once" ]; then
    [ -n "${2:-}" ] || { echo "Uso: $0 --once <arquivo>" >&2; exit 1; }
    process_file "$2"
    exit 0
fi

mkdir -p "$TMP_BASE"
log_msg "Iniciando monitoramento em $WATCH_DIR (close_write, não-recursivo)."

# Sem -r para não monitorar .tmp e evitar consumo excessivo de watches
inotifywait -m -e close_write --format '%w%f' "$WATCH_DIR" | while IFS= read -r file; do
    process_file "$file" || true
done
