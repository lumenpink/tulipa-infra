#!/usr/bin/env bash
# TESTE: Stacks dos tres Esporos nos obis (obizero, obione, obitwo) (#140)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
EXPECTED_TAG="0.1.0-dev-0c74bb5"

FAILED=0

validate_esporo_compose() {
  local node="$1"
  local ip="$2"
  local peer1="$3"
  local peer2="$4"
  local txt="$5"

  grep -qE '^[[:space:]]+esporo:$' <<< "$txt" || { echo "FALHA ($node): servico esporo ausente"; return 1; }
  grep -q "ghcr.io/lumenpink/esporo:\${ESPORO_VERSION:-$EXPECTED_TAG}" <<< "$txt" || { echo "FALHA ($node): imagem pinada $EXPECTED_TAG ausente"; return 1; }
  ! grep -q ':latest' <<< "$txt" || { echo "FALHA ($node): :latest proibido"; return 1; }
  grep -qE 'user:[[:space:]]*"\$\{APP_UID:-1000\}:\$\{APP_GID:-1000\}"' <<< "$txt" || { echo "FALHA ($node): user nao-root 1000:1000 obrigatorio"; return 1; }
  ! grep -qiE 'PASSWORD|SECRET|TOKEN|API_KEY' <<< "$txt" || { echo "FALHA ($node): segredo hardcoded no compose.yaml"; return 1; }
  grep -qE '^[[:space:]]+healthcheck:' <<< "$txt" && grep -q 'http://127.0.0.1:8471/healthz' <<< "$txt" || { echo "FALHA ($node): healthcheck /healthz ausente"; return 1; }
  grep -q "$ip}:8471:8471" <<< "$txt" || { echo "FALHA ($node): porta 8471 nao isolada no IP Tailscale $ip"; return 1; }
  grep -q "ESPORO_NODE_ID=$node" <<< "$txt" || { echo "FALHA ($node): ESPORO_NODE_ID=$node ausente"; return 1; }
  grep -q "https://gossnab.lohn.in/healthz" <<< "$txt" || { echo "FALHA ($node): alvo gossnab.lohn.in/healthz ausente"; return 1; }
  grep -q "$peer1" <<< "$txt" && grep -q "$peer2" <<< "$txt" || { echo "FALHA ($node): pares $peer1 e $peer2 ausentes em ESPORO_PEERS"; return 1; }
  ! grep -qE "ESPORO_PEERS=.*${node}=" <<< "$txt" || { echo "FALHA ($node): no nao deve listar a si mesmo em ESPORO_PEERS"; return 1; }
  return 0
}

node_spec() {
  case "$1" in
    obizero) echo "100.69.210.39 obione=http://100.124.111.43:8471 obitwo=http://100.90.43.39:8471" ;;
    obione)  echo "100.124.111.43 obizero=http://100.69.210.39:8471 obitwo=http://100.90.43.39:8471" ;;
    obitwo)  echo "100.90.43.39 obizero=http://100.69.210.39:8471 obione=http://100.124.111.43:8471" ;;
  esac
}

for node in obizero obione obitwo; do
  read -r ip p1 p2 <<< "$(node_spec "$node")"
  COMPOSE="$REPO_ROOT/$node/stacks/esporo/compose.yaml"
  ENV_EX="$REPO_ROOT/$node/stacks/esporo/.env.example"
  CONF="$REPO_ROOT/shared/blau-ops/hosts/$node.conf"

  if [[ ! -f "$COMPOSE" ]]; then
    echo "FALHA ($node): $COMPOSE nao encontrado."
    FAILED=1
  else
    TXT="$(cat "$COMPOSE")"
    if validate_esporo_compose "$node" "$ip" "$p1" "$p2" "$TXT"; then
      echo "OK ($node): compose.yaml em conformidade."
    else
      FAILED=1
    fi

    if docker compose -f "$COMPOSE" config -q >/dev/null 2>&1; then
      echo "OK ($node): sintaxe validada pelo docker compose."
    else
      echo "FALHA ($node): docker compose config rejeitou $COMPOSE."
      FAILED=1
    fi
  fi

  if [[ -f "$ENV_EX" ]] &&
     grep -q '^ESPORO_NTFY_TOKEN=$' "$ENV_EX" &&
     grep -q '^ESPORO_SMTP2GO_API_KEY=$' "$ENV_EX" &&
     grep -q '^ESPORO_TELEGRAM_TOKEN=$' "$ENV_EX"; then
    echo "OK ($node): .env.example documenta canais com segredos vazios."
  else
    echo "FALHA ($node): .env.example ausente ou incompleto."
    FAILED=1
  fi

  if grep -Eq '^ALLOWED_CONTAINERS=.*\besporo\b' "$CONF" &&
     grep -Eq '^ALLOWED_STACKS=.*\besporo\b' "$CONF"; then
    echo "OK ($node): $node.conf inclui esporo na allowlist."
  else
    echo "FALHA ($node): $node.conf deve incluir esporo em ALLOWED_CONTAINERS e ALLOWED_STACKS."
    FAILED=1
  fi
done

HA_CFG="$REPO_ROOT/obizero/stacks/home/data/ha_config/configuration.yaml"
if [[ -f "$HA_CFG" ]] &&
   grep -qE '^[[:space:]]*name:[[:space:]]*esporo_notify$' "$HA_CFG" &&
   grep -qE '^[[:space:]]*-[[:space:]]*action:[[:space:]]*mobile_app_2311drk48g$' "$HA_CFG" &&
   grep -qE '^[[:space:]]*-[[:space:]]*action:[[:space:]]*mobile_app_tablet_lenovo_tab_plus_lumen$' "$HA_CFG"; then
  echo "OK: configuration.yaml do Home Assistant declara grupo esporo_notify com dispositivos da Lumen."
else
  echo "FALHA: configuration.yaml do Home Assistant deve declarar grupo esporo_notify com celular e tablet da Lumen."
  FAILED=1
fi

# Testes de mutacao (Fase 7 DD-TDD)
OBIZERO_COMPOSE="$REPO_ROOT/obizero/stacks/esporo/compose.yaml"
if [[ -f "$OBIZERO_COMPOSE" ]]; then
  BASE_TXT="$(cat "$OBIZERO_COMPOSE")"
  read -r ip p1 p2 <<< "$(node_spec obizero)"

  MUT1="${BASE_TXT//$EXPECTED_TAG/latest}"
  if validate_esporo_compose obizero "$ip" "$p1" "$p2" "$MUT1" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 1: reintroducao de :latest nao detectada."
    FAILED=1
  else
    echo "OK: Mutante 1 (:latest) detectado."
  fi

  MUT2="$(grep -v 'user:' <<< "$BASE_TXT")"
  if validate_esporo_compose obizero "$ip" "$p1" "$p2" "$MUT2" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 2: remocao de user nao-root nao detectada."
    FAILED=1
  else
    echo "OK: Mutante 2 (user nao-root removido) detectado."
  fi

  MUT3="${BASE_TXT//100.69.210.39/0.0.0.0}"
  if validate_esporo_compose obizero "$ip" "$p1" "$p2" "$MUT3" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 3: bind aberto 0.0.0.0 nao detectado."
    FAILED=1
  else
    echo "OK: Mutante 3 (bind aberto 0.0.0.0) detectado."
  fi
fi

exit "$FAILED"
