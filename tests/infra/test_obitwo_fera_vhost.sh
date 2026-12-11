#!/usr/bin/env bash
# TESTE: Vhost estatico fera.2lp.in no Caddy do obitwo (#117)
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CADDYFILE="$REPO_ROOT/obitwo/stacks/infra/static/caddy/Caddyfile"
COMPOSE="$REPO_ROOT/obitwo/stacks/infra/compose.yml"
FERA_DIR="$REPO_ROOT/obitwo/stacks/infra/static/fera"
FAILED=0
check() { if eval "$2"; then echo "OK: $1"; else echo "FALHA: $1"; FAILED=1; fi; }
check "vhost fera.2lp.in no Caddyfile" "grep -q '^fera.2lp.in {' '$CADDYFILE'"
check "root /srv/fera" "grep -q 'root \* /srv/fera' '$CADDYFILE'"
check "file_server" "grep -q 'file_server' '$CADDYFILE'"
check "volume no compose" "grep -q './static/fera:/srv/fera:ro' '$COMPOSE'"
check "index.html presente" "test -s '$FERA_DIR/index.html'"
check "wasm presente" "test -s '$FERA_DIR/fera-app.wasm'"
check "bundle macroquad presente" "test -s '$FERA_DIR/mq_js_bundle.js'"
exit "$FAILED"
