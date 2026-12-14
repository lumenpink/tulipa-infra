#!/usr/bin/env bash
# TESTE: Zotero always-on em scratchpad do i3 e keepalive via cron (#131)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
I3_CFG="$REPO_ROOT/installers/client/debian/configs/i3_config"
TOGGLE="$REPO_ROOT/installers/client/common/scripts/toggle_zotero.sh"
KEEPALIVE="$REPO_ROOT/installers/client/common/scripts/zotero-keepalive.sh"
INSTALLER="$REPO_ROOT/installers/client/install.sh"

FAILED=0
check() {
    if eval "$2"; then
        echo "OK: $1"
    else
        echo "FALHA: $1"
        FAILED=1
    fi
}

check "i3_config contem bloco 6 for_window Zotero" \
    "grep -qF 'for_window [class=\"Zotero\"] floating enable, move scratchpad' '$I3_CFG'"
check "i3_config contem bindsym Mod+Shift+z" \
    "grep -qF 'bindsym \$mod+Shift+z exec --no-startup-id ~/.config/i3/scripts/toggle_zotero.sh' '$I3_CFG'"
check "i3_config contem exec_always zotero-keepalive" \
    "grep -qF 'exec_always --no-startup-id ~/.config/i3/scripts/zotero-keepalive.sh' '$I3_CFG'"

check "toggle_zotero.sh existe, e executavel e passa bash -n" \
    "test -x '$TOGGLE' && bash -n '$TOGGLE'"
check "zotero-keepalive.sh existe, e executavel e passa bash -n" \
    "test -x '$KEEPALIVE' && bash -n '$KEEPALIVE'"
check "zotero-keepalive.sh evita auto-match em /zotero e verifica zotero-bin" \
    "! grep -qF \"pgrep -f '/zotero'\" '$KEEPALIVE' && grep -q 'zotero-bin' '$KEEPALIVE'"

check "install.sh copia common/scripts para ~/.config/i3/scripts" \
    "grep -q 'common/scripts/' '$INSTALLER'"
check "install.sh agenda zotero-keepalive na crontab de forma idempotente" \
    "grep -q 'zotero-keepalive' '$INSTALLER' && grep -q 'zotero-keepalive (tulipa-infra)' '$INSTALLER'"
check "install.sh passa bash -n e nao possui caminhos obsoletos \$SCRIPT_DIR/configs" \
    "bash -n '$INSTALLER' && ! grep -q '\$SCRIPT_DIR/configs' '$INSTALLER'"

exit "$FAILED"
