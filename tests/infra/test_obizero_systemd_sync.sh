#!/usr/bin/env bash
# ==============================================================================
# Teste hermético de sincronização de scripts e units systemd (Ticket #104)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SYSTEMD_DIR="$REPO_ROOT/roles/systemd"

echo "=== [TEST] 1. Validando sccache.service alinhado com obizero ==="
SCCACHE_UNIT="$SYSTEMD_DIR/sccache.service"
for expected in 'SCCACHE_IDLE_TIMEOUT=0' 'Restart=always' 'RestartSec=2s'; do
    if ! grep -q "$expected" "$SCCACHE_UNIT"; then
        echo "FALHA: $SCCACHE_UNIT não contém '$expected'." >&2
        exit 1
    fi
done

echo "=== [TEST] 2. Validando presença das units customizadas de obizero ==="
for unit in \
    cloudflared.service \
    cloudflared-update.service \
    cloudflared-update.timer \
    msmtpd.service \
    tailscale-mss-clamp.service; do
    if [ ! -f "$SYSTEMD_DIR/$unit" ]; then
        echo "FALHA: Unit $SYSTEMD_DIR/$unit não existe." >&2
        exit 1
    fi
done

echo "=== [TEST] 3. Validando ausência de token hardcoded em cloudflared.service ==="
CLOUDFLARED_UNIT="$SYSTEMD_DIR/cloudflared.service"
if grep -qE -- '--token\s+eyJ' "$CLOUDFLARED_UNIT"; then
    echo "FALHA: $CLOUDFLARED_UNIT contém token JWT hardcoded." >&2
    exit 1
fi
if ! grep -q "EnvironmentFile=/etc/cloudflared/tunnel.env" "$CLOUDFLARED_UNIT"; then
    echo "FALHA: $CLOUDFLARED_UNIT deve referenciar EnvironmentFile=/etc/cloudflared/tunnel.env." >&2
    exit 1
fi

echo "=== [TEST] 4. Validando que media-watchdog.sh usa tulipa-infra ==="
WATCHDOG="$REPO_ROOT/scripts/media-watchdog.sh"
if ! grep -q 'REPO_ROOT="/home/lumen/src/tulipa-infra"' "$WATCHDOG"; then
    echo "FALHA: $WATCHDOG deve apontar para /home/lumen/src/tulipa-infra." >&2
    exit 1
fi

echo "=== [PASS] Todos os testes de sync systemd passaram ==="
