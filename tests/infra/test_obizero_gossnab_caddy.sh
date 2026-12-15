#!/usr/bin/env bash
# ==============================================================================
# TESTE: Authelia, anti-spoofing e excecoes do Gossnab no Caddyfile (#142)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OBIZERO_CADDYFILE="$REPO_ROOT/obizero/stacks/infra/static/caddy/Caddyfile"

FAILED=0

extract_gossnab_block() {
  local file="$1"
  awk '/^gossnab\.\{\$DOMAIN:lohn\.in\} \{/{flag=1} flag; /^\}/{if(flag) exit}' "$file"
}

validate_gossnab_block() {
  local block="$1"

  if [[ -z "$block" ]]; then
    echo "FALHA: Bloco 'gossnab.{\$DOMAIN:lohn.in}' ausente."
    return 1
  fi

  if ! echo "$block" | grep -qE '^[[:space:]]+route \{' ||
     ! echo "$block" | grep -qE '^[[:space:]]+import vpn_only$'; then
    echo "FALHA: 'route {' com 'import vpn_only' ausente no bloco do Gossnab."
    return 1
  fi

  local h
  for h in Remote-User Remote-Groups Remote-Name Remote-Email; do
    if ! echo "$block" | grep -qE "^[[:space:]]+request_header -${h}$"; then
      echo "FALHA: 'request_header -${h}' ausente (anti-spoofing)."
      return 1
    fi
  done

  if echo "$block" | grep -qE 'remote_ip[[:space:]]'; then
    echo "FALHA: Excecao por 'remote_ip' nao deve ser declarada no bloco do Gossnab."
    return 1
  fi

  if ! echo "$block" | grep -qE '^[[:space:]]+@healthz \{' ||
     ! awk '/@healthz \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE '^[[:space:]]+method GET$' ||
     ! awk '/@healthz \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE '^[[:space:]]+path /healthz$'; then
    echo "FALHA: Matcher '@healthz' (GET /healthz) ausente ou incompleto."
    return 1
  fi

  if ! echo "$block" | grep -qE '^[[:space:]]+@webhooks \{' ||
     ! awk '/@webhooks \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE '^[[:space:]]+method POST$' ||
     ! awk '/@webhooks \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE '^[[:space:]]+path /api/v1/webhooks/\*$'; then
    echo "FALHA: Matcher '@webhooks' (POST /api/v1/webhooks/*) ausente ou incompleto."
    return 1
  fi

  if ! echo "$block" | grep -qE '^[[:space:]]+@service_read \{' ||
     ! awk '/@service_read \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE '^[[:space:]]+method GET HEAD$' ||
     ! awk '/@service_read \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE '^[[:space:]]+path /api/v1/\*$' ||
     ! awk '/@service_read \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qF 'header Authorization "Bearer goss_svc_*"'; then
    echo "FALHA: Matcher '@service_read' (GET/HEAD /api/v1/* com Bearer goss_svc_*) ausente ou incompleto."
    return 1
  fi

  if ! echo "$block" | grep -qE '^[[:space:]]+@kombinat_deploy \{' ||
     ! awk '/@kombinat_deploy \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE '^[[:space:]]+method POST$' ||
     ! awk '/@kombinat_deploy \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qE '^[[:space:]]+path /api/v1/events/deployment$' ||
     ! awk '/@kombinat_deploy \{/{flag=1; next} flag && /\}/{exit} flag{print}' <<< "$block" | grep -qF 'header Authorization "Bearer goss_svc_*"'; then
    echo "FALHA: Matcher '@kombinat_deploy' (POST /api/v1/events/deployment com Bearer goss_svc_*) ausente ou incompleto."
    return 1
  fi

  if echo "$block" | grep -qF 'header Authorization "Bearer *"'; then
    echo "FALHA: Wildcard aberto 'Bearer *' nao permitido; usar prefixo 'Bearer goss_svc_*'."
    return 1
  fi

  local matcher
  for matcher in @healthz @webhooks @service_read @kombinat_deploy; do
    if ! echo "$block" | grep -qE "^[[:space:]]+handle ${matcher} \{"; then
      echo "FALHA: Bloco 'handle ${matcher} {' ausente."
      return 1
    fi
    if ! awk "/handle ${matcher} \{/{flag=1; next} flag && /\}/{exit} flag{print}" <<< "$block" | grep -qE '^[[:space:]]+reverse_proxy gossnabd:8080$'; then
      echo "FALHA: 'reverse_proxy gossnabd:8080' ausente em 'handle ${matcher}'."
      return 1
    fi
  done

  if ! echo "$block" | grep -qE '^[[:space:]]+forward_auth aaa:9091 \{' ||
     ! echo "$block" | grep -qE '^[[:space:]]+uri /api/authz/forward-auth$' ||
     ! echo "$block" | grep -qE '^[[:space:]]+copy_headers Remote-User Remote-Groups Remote-Name Remote-Email$'; then
    echo "FALHA: Configuracao de 'forward_auth aaa:9091' ausente ou incompleta."
    return 1
  fi

  if ! echo "$block" | grep -qE '^[[:space:]]+handle_errors \{' ||
     ! echo "$block" | grep -qE '^[[:space:]]+not header Authorization \*$'; then
    echo "FALHA: Bloco 'handle_errors' com guarda 'not header Authorization *' ausente."
    return 1
  fi

  local vpn_line strip_line first_handle_line auth_line
  vpn_line="$(echo "$block" | grep -nE '^[[:space:]]+import vpn_only$' | head -n1 | cut -d: -f1)"
  strip_line="$(echo "$block" | grep -nE '^[[:space:]]+request_header -Remote-Email$' | head -n1 | cut -d: -f1)"
  first_handle_line="$(echo "$block" | grep -nE '^[[:space:]]+handle @' | head -n1 | cut -d: -f1)"
  auth_line="$(echo "$block" | grep -nE '^[[:space:]]+forward_auth aaa:9091 \{' | head -n1 | cut -d: -f1)"

  if [[ "$vpn_line" -ge "$strip_line" ]]; then
    echo "FALHA: 'import vpn_only' deve vir antes da limpeza de headers."
    return 1
  fi

  if [[ "$strip_line" -ge "$first_handle_line" ]]; then
    echo "FALHA: Limpeza de headers 'request_header -Remote-*' deve vir antes dos blocos 'handle'."
    return 1
  fi

  local handle_line
  for matcher in @healthz @webhooks @service_read @kombinat_deploy; do
    handle_line="$(echo "$block" | grep -nE "^[[:space:]]+handle ${matcher} \{" | head -n1 | cut -d: -f1)"
    if [[ "$handle_line" -ge "$auth_line" ]]; then
      echo "FALHA: 'handle ${matcher}' (linha $handle_line) deve vir antes de 'forward_auth aaa:9091' (linha $auth_line)."
      return 1
    fi
  done

  return 0
}

echo "==> Executando testes do vhost gossnab.{\$DOMAIN:lohn.in} no Caddyfile do Obizero..."

if [[ ! -f "$OBIZERO_CADDYFILE" ]]; then
  echo "FALHA: Arquivo $OBIZERO_CADDYFILE nao encontrado."
  exit 1
fi

GOSSNAB_BLOCK="$(extract_gossnab_block "$OBIZERO_CADDYFILE")"
if ! validate_gossnab_block "$GOSSNAB_BLOCK"; then
  FAILED=1
else
  echo "OK: Bloco gossnab.{\$DOMAIN:lohn.in} atende todos os criterios."
fi

echo "==> Executando testes de mutacao..."

MUT1="$(echo "$GOSSNAB_BLOCK" | grep -v 'request_header -Remote-User')"
if validate_gossnab_block "$MUT1" >/dev/null 2>&1; then
  echo "FALHA MUTANTE 1: Remocao de 'request_header -Remote-User' nao foi detectada."
  FAILED=1
else
  echo "OK: Mutante 1 (remocao de anti-spoofing Remote-User) detectado."
fi

MUT2="$(echo "$GOSSNAB_BLOCK" | grep -v 'import vpn_only')"
if validate_gossnab_block "$MUT2" >/dev/null 2>&1; then
  echo "FALHA MUTANTE 2: Remocao de 'import vpn_only' nao foi detectada."
  FAILED=1
else
  echo "OK: Mutante 2 (remocao de import vpn_only) detectado."
fi

MUT3="$(echo "$GOSSNAB_BLOCK" | sed 's/Bearer goss_svc_\*/Bearer */g')"
if validate_gossnab_block "$MUT3" >/dev/null 2>&1; then
  echo "FALHA MUTANTE 3: Relaxamento para 'Bearer *' nao foi detectado."
  FAILED=1
else
  echo "OK: Mutante 3 (relaxamento para Bearer *) detectado."
fi

MUT4="$(echo "$GOSSNAB_BLOCK" | awk '
  /handle @service_read \{/ { in_svc=1; svc=$0 "\n"; next }
  in_svc { svc=svc $0 "\n"; if (/^[[:space:]]*\}/) { in_svc=0 } next }
  /handle_errors \{/ { printf "%s", svc }
  { print }
')"
if validate_gossnab_block "$MUT4" >/dev/null 2>&1; then
  echo "FALHA MUTANTE 4: Inversao de ordem (handle @service_read apos forward_auth) nao foi detectada."
  FAILED=1
else
  echo "OK: Mutante 4 (handle @service_read apos forward_auth) detectado."
fi

if [[ $FAILED -ne 0 ]]; then
  echo "==> FALHA: Testes do Caddyfile do Gossnab reprovados."
  exit 1
fi

echo "==> SUCESSO: Todos os testes estaticos e de mutacao do Caddyfile do Gossnab passaram."
