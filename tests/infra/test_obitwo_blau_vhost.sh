#!/usr/bin/env bash
# TESTE: Vhost blau.2lp.in no Caddy do obitwo para tenant do Trama (#143)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CADDYFILE="$REPO_ROOT/obitwo/stacks/infra/static/caddy/Caddyfile"
TRAMA_COMPOSE="$REPO_ROOT/obitwo/stacks/trama/compose.yaml"
DNSMASQ_CONF="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"
OBIONE_CADDYFILE="$REPO_ROOT/obione/stacks/infra/static/caddy/Caddyfile"

FAILED=0
check() {
  if eval "$2"; then
    echo "OK: $1"
  else
    echo "FALHA: $1"
    FAILED=1
  fi
}

extract_blau_block() {
  awk '
    /^blau\.2lp\.in[[:space:]]*\{/ { in_block=1 }
    in_block { print }
    in_block && /^\}/ { exit }
  ' "$CADDYFILE"
}

check "Caddyfile do obitwo declara bloco blau.2lp.in" \
  "grep -Eq '^blau\.2lp\.in[[:space:]]*\{' '$CADDYFILE'"

check "Bloco blau.2lp.in faz reverse_proxy para trama:3000" \
  "extract_blau_block | grep -Eq '^[[:space:]]*reverse_proxy[[:space:]]+trama:3000([[:space:]]|$)'"

check "Caddyfile do obitwo preserva bloco trama.2lp.in" \
  "grep -Eq '^trama\.2lp\.in[[:space:]]*\{' '$CADDYFILE'"

check "Caddyfile do obione nao declara blau.2lp.in" \
  "! grep -q 'blau\.2lp\.in' '$OBIONE_CADDYFILE'"

check "Nenhuma stack separada obitwo/stacks/blau foi criada" \
  "test ! -d '$REPO_ROOT/obitwo/stacks/blau'"

check "compose.yaml do trama nao expoe ports novas no host" \
  "! grep -Eq '^[[:space:]]*ports:' '$TRAMA_COMPOSE'"

check "dnsmasq.conf nao declara blau.2lp.in (resolve pela internet)" \
  "! grep -q 'blau\.2lp\.in' '$DNSMASQ_CONF'"

if command -v docker >/dev/null 2>&1 && docker image inspect caddy:alpine >/dev/null 2>&1; then
  check "Sintaxe do Caddyfile do obitwo valida via caddy adapt" \
    "caddy_out=\$(cat '$CADDYFILE' | docker run --rm -i caddy:alpine caddy adapt --adapter caddyfile --config - 2>&1)"
else
  echo "INFO: caddy:alpine indisponivel localmente; validacao sintatica do Caddyfile ignorada."
fi

exit "$FAILED"
