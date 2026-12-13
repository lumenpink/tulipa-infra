#!/usr/bin/env bash
# Helper para comparar CHECKOUT_DIR/<node>/stacks com STACKS_DIR (#123)
set -euo pipefail

CONF_FILE="${1:-/etc/blau-ops/host.conf}"
# shellcheck disable=SC1090
source "$CONF_FILE"

SRC_PREFIX="$NODE_NAME/stacks/"
found_drift=0

while IFS= read -r rel; do
    sub="${rel#"$SRC_PREFIX"}"
    src="$CHECKOUT_DIR/$rel"
    dst="$STACKS_DIR/$sub"
    if [ ! -f "$dst" ]; then
        echo "AUSENTE_NO_HOST: $sub"
        found_drift=1
    elif ! cmp -s "$src" "$dst"; then
        echo "DIVERGENTE: $sub"
        found_drift=1
    fi
done < <(git -C "$CHECKOUT_DIR" ls-files "$SRC_PREFIX")

if [ -d "$STACKS_DIR" ]; then
    while IFS= read -r dst; do
        sub="${dst#"$STACKS_DIR/"}"
        case "$sub" in
            */.env|*/.env.example|.env|.env.example) continue ;;
        esac
        if git -C "$CHECKOUT_DIR" check-ignore -q "$SRC_PREFIX$sub" 2>/dev/null; then
            continue
        fi
        if [ ! -f "$CHECKOUT_DIR/$SRC_PREFIX$sub" ]; then
            echo "EXTRA_NO_HOST: $sub"
            found_drift=1
        fi
    done < <(find "$STACKS_DIR" \( -name data -o -name cache -o -name logs -o -name config -o -name content \) -prune -o -type f -print)
fi

if [ "$found_drift" -eq 0 ]; then
    echo "OK: sem drift entre $CHECKOUT_DIR e $STACKS_DIR."
fi
