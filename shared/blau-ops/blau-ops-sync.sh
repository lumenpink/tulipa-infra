#!/usr/bin/env bash
# Helper para sync fast-forward em CHECKOUT_DIR (e copia em SYNC_MODE=copy) (#123)
set -euo pipefail

CONF_FILE="${1:-/etc/blau-ops/host.conf}"
# shellcheck disable=SC1090
source "$CONF_FILE"

BRANCH="$(git -C "$CHECKOUT_DIR" symbolic-ref --short HEAD 2>/dev/null || true)"
if [ "$BRANCH" != "main" ]; then
    echo "RECUSADO: checkout fora da branch main ($BRANCH)" >&2
    exit 1
fi

DIRTY="$(git -C "$CHECKOUT_DIR" status --porcelain 2>/dev/null || true)"
if [ -n "$DIRTY" ]; then
    echo "RECUSADO: checkout com alteracoes locais; rode drift antes" >&2
    exit 1
fi

BEFORE_SHA="$(git -C "$CHECKOUT_DIR" rev-parse HEAD)"
git -C "$CHECKOUT_DIR" pull --ff-only
AFTER_SHA="$(git -C "$CHECKOUT_DIR" rev-parse HEAD)"
if [ "$BEFORE_SHA" != "$AFTER_SHA" ]; then
    git -C "$CHECKOUT_DIR" log --oneline "$BEFORE_SHA..$AFTER_SHA"
fi

if [ "${SYNC_MODE:-}" = "copy" ]; then
    SRC_PREFIX="$NODE_NAME/stacks/"
    while IFS= read -r rel; do
        sub="${rel#"$SRC_PREFIX"}"
        src="$CHECKOUT_DIR/$rel"
        dst="$STACKS_DIR/$sub"
        mkdir -p "$(dirname "$dst")"
        cp -a "$src" "$dst"
    done < <(git -C "$CHECKOUT_DIR" ls-files "$SRC_PREFIX")
    "$(dirname "$0")/blau-ops-drift" "$CONF_FILE" 2>/dev/null || \
        "$(dirname "$0")/blau-ops-drift.sh" "$CONF_FILE" || true
fi
