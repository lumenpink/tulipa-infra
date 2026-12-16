#!/usr/bin/env bash
# Gera /etc/sudoers.d/blau-ops sem curingas (*) a partir de host.conf (#123)
set -euo pipefail

CONF_FILE="${1:-/etc/blau-ops/host.conf}"
if [ ! -f "$CONF_FILE" ]; then
    echo "Config nao encontrada: $CONF_FILE" >&2
    exit 1
fi

# shellcheck disable=SC1090
source "$CONF_FILE"

echo "# Gerado automaticamente por render-sudoers.sh para $NODE_NAME"
echo "Defaults:blau !requiretty"
echo "blau ALL=(root) NOPASSWD: /usr/bin/ss -tulpn"
echo "blau ALL=(root) NOPASSWD: /usr/bin/docker ps -a"
echo "blau ALL=(root) NOPASSWD: /usr/bin/docker image prune -f"
echo "blau ALL=(root) NOPASSWD: /usr/bin/apt-get update"
echo "blau ALL=(root) NOPASSWD: /usr/local/sbin/blau-ops-apt-install"
echo "blau ALL=(root) NOPASSWD: /bin/systemctl reboot"

IFS=',' read -ra UNITS <<< "${ALLOWED_UNITS:-}"
for u in "${UNITS[@]}"; do
    [ -n "$u" ] || continue
    echo "blau ALL=(root) NOPASSWD: /bin/systemctl status $u --no-pager"
    echo "blau ALL=(root) NOPASSWD: /bin/systemctl restart $u"
    echo "blau ALL=(root) NOPASSWD: /bin/systemctl reload $u"
    echo "blau ALL=(root) NOPASSWD: /usr/bin/journalctl -u $u -n 500 --no-pager"
done

IFS=',' read -ra CONTAINERS <<< "${ALLOWED_CONTAINERS:-}"
for c in "${CONTAINERS[@]}"; do
    [ -n "$c" ] || continue
    echo "blau ALL=(root) NOPASSWD: /usr/bin/docker restart $c"
    echo "blau ALL=(root) NOPASSWD: /usr/bin/docker logs --tail 500 $c"
    echo "blau ALL=(root) NOPASSWD: /usr/bin/docker inspect --format {{.Image}} $c"
    if [ "$c" = "blau-sandbox" ]; then
        echo "blau ALL=(root) NOPASSWD: /usr/bin/docker exec -i blau-sandbox /bin/bash"
        echo "blau ALL=(root) NOPASSWD: /usr/bin/docker exec -it blau-sandbox tmux new-session -A -s blau"
        echo "blau ALL=(root) NOPASSWD: /usr/bin/docker inspect --format {{.State.Status}} health={{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}} started={{.State.StartedAt}} cpus={{.HostConfig.NanoCpus}} mem={{.HostConfig.Memory}} pids={{.HostConfig.PidsLimit}} blau-sandbox"
    fi
done

IFS=',' read -ra STACKS <<< "${ALLOWED_STACKS:-}"
for s in "${STACKS[@]}"; do
    [ -n "$s" ] || continue
    CF="$STACKS_DIR/$s/compose.yaml"
    echo "blau ALL=(root) NOPASSWD: /usr/bin/docker compose -f $CF ps"
    echo "blau ALL=(root) NOPASSWD: /usr/bin/docker compose -f $CF pull"
    echo "blau ALL=(root) NOPASSWD: /usr/bin/docker compose -f $CF up -d --remove-orphans"
    echo "blau ALL=(root) NOPASSWD: /usr/bin/docker compose -f $CF images -q"
done

if [ -n "${CHECKOUT_DIR:-}" ]; then
    echo "blau ALL=($STACKS_USER) NOPASSWD: /usr/local/sbin/blau-ops-drift"
    echo "blau ALL=($STACKS_USER) NOPASSWD: /usr/local/sbin/blau-ops-sync"
fi

if [ "${NODE_NAME:-}" = "obizero" ]; then
    echo "blau ALL=(root) NOPASSWD: /usr/local/bin/blau-agy-launch"
    echo "blau ALL=(root) NOPASSWD: /usr/local/sbin/blau-agy-ctl"
fi
