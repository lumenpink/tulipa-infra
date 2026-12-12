#!/usr/bin/env bash
# Helper para copiar arquivos rastreados de CHECKOUT_DIR/<node>/stacks -> STACKS_DIR (#123)
set -euo pipefail

CONF_FILE="${1:-/etc/blau-ops/host.conf}"
# shellcheck disable=SC1090
source "$CONF_FILE"

SRC_PREFIX="$NODE_NAME/stacks/"
while IFS= read -r rel; do
    sub="${rel#"$SRC_PREFIX"}"
    src="$CHECKOUT_DIR/$rel"
    dst="$STACKS_DIR/$sub"
    mkdir -p "$(dirname "$dst")"
    cp -a "$src" "$dst"
done < <(git -C "$CHECKOUT_DIR" ls-files "$SRC_PREFIX")
