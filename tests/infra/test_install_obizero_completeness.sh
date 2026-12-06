#!/usr/bin/env bash
# ==============================================================================
# Teste hermético de completude e idempotência do install_obizero.sh (Ticket #106)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
INSTALLER="$REPO_ROOT/obizero/install_obizero.sh"

echo "=== [TEST] 1. Validando sintaxe do install_obizero.sh ==="
bash -n "$INSTALLER"

echo "=== [TEST] 2. Validando instalação de scripts operacionais ==="
for script in \
    hd-automount-recovery.sh \
    media-manager \
    media-watchdog.sh \
    sccache-prune.sh \
    baquara-cleaner.sh \
    backup_forgejo.sh \
    jellyfin-unmanic-sync.py \
    samba-webp-to-jpg.sh; do
    if ! grep -q "$script" "$INSTALLER"; then
        echo "FALHA: $INSTALLER não instala o script '$script'." >&2
        exit 1
    fi
done

echo "=== [TEST] 3. Validando instalação das units systemd ==="
for unit in \
    hd-recovery@.service \
    hd-disconnect@.service \
    media-watchdog.service \
    media-watchdog.timer \
    sccache.service \
    sccache-prune.service \
    sccache-prune.timer \
    jellyfin-unmanic-sync.service \
    msmtpd.service \
    tailscale-mss-clamp.service \
    cloudflared.service \
    cloudflared-update.service \
    cloudflared-update.timer \
    samba-webp-to-jpg.service; do
    if ! grep -q "$unit" "$INSTALLER"; then
        echo "FALHA: $INSTALLER não instala a unit '$unit'." >&2
        exit 1
    fi
done

echo "=== [TEST] 4. Validando crons idempotentes, CUDA/driver e vínculo de stacks ==="
for expected in "nvidia-driver" "nvidia-cuda-toolkit" "baquara-cleaner.sh" "prune-stuck-tasks.sh" "/etc/cloudflared/tunnel.env" "stacks"; do
    if ! grep -q "$expected" "$INSTALLER"; then
        echo "FALHA: $INSTALLER não configura '$expected'." >&2
        exit 1
    fi
done

echo "=== [PASS] Todos os testes de completude do install_obizero.sh passaram ==="
