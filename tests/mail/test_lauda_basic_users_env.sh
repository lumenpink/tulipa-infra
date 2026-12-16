#!/usr/bin/env bash
# TESTE: Configuracao fail-closed de LAUDA_BASIC_USERS no mail/compose.yaml (#144)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE="$REPO_ROOT/obizero/stacks/mail/compose.yaml"
ENV_EX="$REPO_ROOT/obizero/stacks/mail/.env.example"

FAILED=0

validate_compose_txt() {
  local txt="$1"
  echo "$txt" | grep -qE '^[[:space:]]+-[[:space:]]+LAUDA_BASIC_USERS=\$\{LAUDA_BASIC_USERS\}$' || return 1
  ! echo "$txt" | grep -q '\${LAUDA_BASIC_USERS:-' || return 1
  return 0
}

validate_env_ex_txt() {
  local txt="$1"
  echo "$txt" | grep -qE '^LAUDA_BASIC_USERS=$' || return 1
  return 0
}

COMPOSE_TXT="$(cat "$COMPOSE")"
ENV_EX_TXT="$(cat "$ENV_EX")"

if validate_compose_txt "$COMPOSE_TXT"; then
  echo "OK: mail/compose.yaml declara LAUDA_BASIC_USERS=\${LAUDA_BASIC_USERS} sem default."
else
  echo "FALHA: mail/compose.yaml deve declarar LAUDA_BASIC_USERS=\${LAUDA_BASIC_USERS} sem default."
  FAILED=1
fi

if validate_env_ex_txt "$ENV_EX_TXT"; then
  echo "OK: mail/.env.example documenta LAUDA_BASIC_USERS= vazio."
else
  echo "FALHA: mail/.env.example deve documentar LAUDA_BASIC_USERS= sem valor literal."
  FAILED=1
fi

docker compose -f "$COMPOSE" config -q
echo "OK: sintaxe do mail/compose.yaml validada."

# Testes de mutacao (Fase 7 DD-TDD)
MUT1="$(echo "$COMPOSE_TXT" | grep -v 'LAUDA_BASIC_USERS')"
if validate_compose_txt "$MUT1"; then
  echo "FALHA MUTANTE 1: remocao de LAUDA_BASIC_USERS nao detectada."
  FAILED=1
else
  echo "OK: Mutante 1 (remocao de LAUDA_BASIC_USERS) detectado."
fi

MUT2="$(echo "$COMPOSE_TXT" | sed 's/\${LAUDA_BASIC_USERS}/\${LAUDA_BASIC_USERS:-lumen:123}/')"
if validate_compose_txt "$MUT2"; then
  echo "FALHA MUTANTE 2: default hardcoded em LAUDA_BASIC_USERS nao detectado."
  FAILED=1
else
  echo "OK: Mutante 2 (default hardcoded) detectado."
fi

MUT3="$(printf '%s\nLAUDA_BASIC_USERS=lumen:vazada\n' "$(echo "$ENV_EX_TXT" | grep -v '^LAUDA_BASIC_USERS=')")"
if validate_env_ex_txt "$MUT3"; then
  echo "FALHA MUTANTE 3: senha literal em .env.example nao detectada."
  FAILED=1
else
  echo "OK: Mutante 3 (senha literal em .env.example) detectado."
fi

exit "$FAILED"
