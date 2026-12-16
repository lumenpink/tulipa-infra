#!/usr/bin/env bash
# Provisionamento idempotente do acesso limitado blau-ops (#123)
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Uso: sudo $0 <obizero|obione|obitwo>" >&2
    exit 1
fi

NODE="$1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF_SRC="$SCRIPT_DIR/hosts/$NODE.conf"

if [ ! -f "$CONF_SRC" ]; then
    echo "Configuracao de host nao encontrada: $CONF_SRC" >&2
    exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "Este script deve ser executado como root." >&2
    exit 1
fi

BLAU_KEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID1imYI5MgboLD4QLbPXwuT/t2IJNDZcu1wbnkQmFxn4 blau"

# 1. Usuario dedicado blau sem senha e sem grupo docker
if ! id blau >/dev/null 2>&1; then
    useradd -m -s /bin/bash -c "Blau Ops" blau
    passwd -l blau >/dev/null
fi
gpasswd -d blau docker >/dev/null 2>&1 || true

# 2. Chave SSH restrita a Tailscale + wrapper
install -d -m 700 -o blau -g blau /home/blau/.ssh
AUTH_LINE="no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-user-rc,from=\"100.64.0.0/10\",command=\"/usr/local/bin/blau-ops\" $BLAU_KEY"
printf '%s\n' "$AUTH_LINE" > /home/blau/.ssh/authorized_keys
chown blau:blau /home/blau/.ssh/authorized_keys
chmod 600 /home/blau/.ssh/authorized_keys

# 3. Configuracao, wrapper e helpers root-owned
install -d -m 755 -o root -g root /etc/blau-ops
install -m 644 -o root -g root "$CONF_SRC" /etc/blau-ops/host.conf
install -m 755 -o root -g root "$SCRIPT_DIR/blau-ops.sh" /usr/local/bin/blau-ops
install -m 755 -o root -g root "$SCRIPT_DIR/blau-ops-apt-install.sh" /usr/local/sbin/blau-ops-apt-install
install -m 755 -o root -g root "$SCRIPT_DIR/blau-ops-drift.sh" /usr/local/sbin/blau-ops-drift
install -m 755 -o root -g root "$SCRIPT_DIR/blau-ops-sync.sh" /usr/local/sbin/blau-ops-sync

if [ "$NODE" = "obizero" ]; then
    install -m 755 -o root -g root "$SCRIPT_DIR/blau-agy-launch.sh" /usr/local/bin/blau-agy-launch
    install -m 755 -o root -g root "$SCRIPT_DIR/blau-agy-ctl.sh" /usr/local/sbin/blau-agy-ctl
    install -m 644 -o root -g root "$SCRIPT_DIR/agy-repos.conf" /etc/blau-ops/agy-repos.conf
    install -d -m 750 -o root -g root /var/log/blau-ops
    install -d -m 755 -o root -g root /run/blau-ops
    printf 'd /run/blau-ops 0755 root root -\n' > /etc/tmpfiles.d/blau-ops.conf
    chmod 644 /etc/tmpfiles.d/blau-ops.conf
fi

# 4. Log de auditoria gravavel pelo usuario blau
touch /var/log/blau-ops.log
chown blau:adm /var/log/blau-ops.log 2>/dev/null || chown blau:blau /var/log/blau-ops.log
chmod 640 /var/log/blau-ops.log

# 5. Sudoers sem curingas + validacao
TMP_SUDO="$(mktemp)"
"$SCRIPT_DIR/render-sudoers.sh" /etc/blau-ops/host.conf > "$TMP_SUDO"
chmod 440 "$TMP_SUDO"
visudo -cf "$TMP_SUDO"
mv "$TMP_SUDO" /etc/sudoers.d/blau-ops
chown root:root /etc/sudoers.d/blau-ops
chmod 440 /etc/sudoers.d/blau-ops
visudo -c

# 6. Validacao da configuracao SSHD
sshd -t

echo "OK: blau-ops provisionado em $NODE."
