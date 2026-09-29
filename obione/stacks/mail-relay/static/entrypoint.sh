#!/bin/bash
set -e

export DOMAIN="${DOMAIN:-lohn.in}"
export RELAY_HOSTNAME="${RELAY_HOSTNAME:-mail-relay.${DOMAIN}}"
export OBIZERO_TAILSCALE_IP="${OBIZERO_TAILSCALE_IP:-100.69.210.39}"
export OBIZERO_MAIL_PORT="${OBIZERO_MAIL_PORT:-25}"
export RELAY_DOMAINS="${RELAY_DOMAINS:-${DOMAIN}, *.${DOMAIN}}"

echo "📧 Iniciando Postfix Store-and-Forward Relay..."
echo "  - Domínio: ${DOMAIN}"
echo "  - Hostname: ${RELAY_HOSTNAME}"
echo "  - Domínios de Relay: ${RELAY_DOMAINS}"
echo "  - Encaminhando para obizero: ${OBIZERO_TAILSCALE_IP}:${OBIZERO_MAIL_PORT}"

# Renderizar main.cf a partir das variáveis de ambiente
envsubst '${DOMAIN} ${RELAY_HOSTNAME} ${OBIZERO_TAILSCALE_IP} ${OBIZERO_MAIL_PORT} ${RELAY_DOMAINS}' < /etc/postfix/main.cf.template > /etc/postfix/main.cf

# Garantir permissões corretas no spool de fila
postfix check || true
/usr/sbin/postfix set-permissions || true

echo "🚀 Postfix pronto. Escutando na porta 25..."
exec /usr/sbin/postfix start-fg
