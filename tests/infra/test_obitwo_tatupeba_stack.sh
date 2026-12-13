#!/usr/bin/env bash
# TESTE: Tatupeba UID configuravel e P2P no watcher do blog (#124)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TATUPEBA_COMPOSE="$REPO_ROOT/obitwo/stacks/tatupeba/compose.yaml"
WATCHER_ENTRY="$REPO_ROOT/obitwo/stacks/blog/watcher/entrypoint.sh"

grep -q 'user:.*APP_UID.*APP_GID' "$TATUPEBA_COMPOSE"
docker compose -f "$TATUPEBA_COMPOSE" config -q
grep -q 'P2P_NOTIFY_HOST' "$WATCHER_ENTRY"

echo "OK: tatupeba e watcher do blog validados."
