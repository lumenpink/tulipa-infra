#!/usr/bin/env bash
# TESTE: Stacks dos tres Esporos nos obis (obizero, obione, obitwo) (#140, #167)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
EXPECTED_TAG="0.1.0-dev-d9533cc"

FAILED=0

validate_esporo_compose() {
  local node="$1"
  local ip="$2"
  local peer1="$3"
  local peer2="$4"
  local txt="$5"

  grep -qE '^[[:space:]]+esporo:$' <<< "$txt" || { echo "FALHA ($node): servico esporo ausente"; return 1; }
  grep -qE "^[[:space:]]+image:[[:space:]]*ghcr\.io/lumenpink/esporo:${EXPECTED_TAG}$" <<< "$txt" || { echo "FALHA ($node): imagem fixa ghcr.io/lumenpink/esporo:$EXPECTED_TAG ausente"; return 1; }
  ! grep -q ':latest' <<< "$txt" || { echo "FALHA ($node): :latest proibido"; return 1; }
  grep -qE 'user:[[:space:]]*"\$\{APP_UID:-1000\}:\$\{APP_GID:-1000\}"' <<< "$txt" || { echo "FALHA ($node): user nao-root 1000:1000 obrigatorio"; return 1; }
  ! grep -qiE 'PASSWORD|SECRET|TOKEN|API_KEY' <<< "$txt" || { echo "FALHA ($node): segredo hardcoded no compose.yaml"; return 1; }
  grep -qE '^[[:space:]]+env_file:' <<< "$txt" && grep -qE '^[[:space:]]+-[[:space:]]+(path:[[:space:]]*)?\.env$' <<< "$txt" || { echo "FALHA ($node): env_file apontando para .env ausente"; return 1; }
  ! grep -qE 'ESPORO_TARGET_URL|ESPORO_TARGET_HOST_NODE|ESPORO_VERSION' <<< "$txt" || { echo "FALHA ($node): variavel legada (ESPORO_TARGET_URL/ESPORO_TARGET_HOST_NODE/ESPORO_VERSION) presente no compose.yaml"; return 1; }
  grep -qE '^[[:space:]]+healthcheck:' <<< "$txt" && grep -q 'http://127.0.0.1:8471/healthz' <<< "$txt" || { echo "FALHA ($node): healthcheck /healthz ausente"; return 1; }
  grep -q "$ip}:8471:8471" <<< "$txt" || { echo "FALHA ($node): porta 8471 nao isolada no IP Tailscale $ip"; return 1; }
  grep -q "ESPORO_NODE_ID=$node" <<< "$txt" || { echo "FALHA ($node): ESPORO_NODE_ID=$node ausente"; return 1; }
  grep -q "$peer1" <<< "$txt" && grep -q "$peer2" <<< "$txt" || { echo "FALHA ($node): pares $peer1 e $peer2 ausentes em ESPORO_PEERS"; return 1; }
  ! grep -qE "ESPORO_PEERS=.*${node}=" <<< "$txt" || { echo "FALHA ($node): no nao deve listar a si mesmo em ESPORO_PEERS"; return 1; }
  return 0
}

validate_esporo_env_example() {
  local node="$1"
  local env_txt="$2"

  grep -qE '^ESPORO_TARGETS=[^[:space:]]+\|https?://[^|]+\|[0-9]+\|[^|]*\|[^;]+' <<< "$env_txt" || { echo "FALHA ($node): .env.example deve documentar ESPORO_TARGETS no contrato v1.1"; return 1; }
  ! grep -qE '^(ESPORO_VERSION|ESPORO_TARGET_URL|ESPORO_TARGET_HOST_NODE)=' <<< "$env_txt" || { echo "FALHA ($node): .env.example ainda contem variaveis legadas da v1"; return 1; }
  grep -q '^ESPORO_NTFY_TOKEN=$' <<< "$env_txt" &&
    grep -q '^ESPORO_SMTP2GO_API_KEY=$' <<< "$env_txt" &&
    grep -q '^ESPORO_TELEGRAM_TOKEN=$' <<< "$env_txt" || { echo "FALHA ($node): .env.example nao documenta canais com segredos vazios"; return 1; }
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

  if [[ ! -f "$ENV_EX" ]]; then
    echo "FALHA ($node): $ENV_EX nao encontrado."
    FAILED=1
  else
    ENV_TXT="$(cat "$ENV_EX")"
    if validate_esporo_env_example "$node" "$ENV_TXT"; then
      echo "OK ($node): .env.example em conformidade com contrato v1.1."
    else
      FAILED=1
    fi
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

  MUT2="${BASE_TXT//$EXPECTED_TAG/0.1.0-dev-0c74bb5}"
  if validate_esporo_compose obizero "$ip" "$p1" "$p2" "$MUT2" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 2: regressao para imagem v1 nao detectada."
    FAILED=1
  else
    echo "OK: Mutante 2 (regressao de imagem v1) detectado."
  fi

  MUT3="$(grep -v 'user:' <<< "$BASE_TXT")"
  if validate_esporo_compose obizero "$ip" "$p1" "$p2" "$MUT3" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 3: remocao de user nao-root nao detectada."
    FAILED=1
  else
    echo "OK: Mutante 3 (user nao-root removido) detectado."
  fi

  MUT4="${BASE_TXT//100.69.210.39/0.0.0.0}"
  if validate_esporo_compose obizero "$ip" "$p1" "$p2" "$MUT4" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 4: bind aberto 0.0.0.0 nao detectado."
    FAILED=1
  else
    echo "OK: Mutante 4 (bind aberto 0.0.0.0) detectado."
  fi

  MUT5="${BASE_TXT}
      - ESPORO_TARGET_URL=https://gossnab.lohn.in/healthz"
  if validate_esporo_compose obizero "$ip" "$p1" "$p2" "$MUT5" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 5: volta de ESPORO_TARGET_URL no compose nao detectada."
    FAILED=1
  else
    echo "OK: Mutante 5 (volta do legado no compose) detectado."
  fi

  MUT6="$(grep -vE 'env_file:|path: \.env' <<< "$BASE_TXT")"
  if validate_esporo_compose obizero "$ip" "$p1" "$p2" "$MUT6" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 6: remocao de env_file .env nao detectada."
    FAILED=1
  else
    echo "OK: Mutante 6 (remocao de env_file .env) detectado."
  fi
fi

OBIZERO_ENV_EX="$REPO_ROOT/obizero/stacks/esporo/.env.example"
if [[ -f "$OBIZERO_ENV_EX" ]]; then
  BASE_ENV="$(cat "$OBIZERO_ENV_EX")"

  MUT7="$(grep -v '^ESPORO_TARGETS=' <<< "$BASE_ENV")"
  if validate_esporo_env_example obizero "$MUT7" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 7: remocao de ESPORO_TARGETS no .env.example nao detectada."
    FAILED=1
  else
    echo "OK: Mutante 7 (remocao de ESPORO_TARGETS) detectado."
  fi

  MUT8="${BASE_ENV}
ESPORO_TARGET_URL=https://gossnab.lohn.in/healthz"
  if validate_esporo_env_example obizero "$MUT8" >/dev/null 2>&1; then
    echo "FALHA MUTANTE 8: volta de legado no .env.example nao detectada."
    FAILED=1
  else
    echo "OK: Mutante 8 (volta do legado no .env.example) detectado."
  fi
fi

exit "$FAILED"
