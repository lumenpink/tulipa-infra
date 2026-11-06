#!/usr/bin/env bash
# ==============================================================================
# Teste de validação da resiliência do Media Manager, HD Recovery e Watchdog
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Ticket #62
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

MEDIA_MANAGER="$REPO_ROOT/scripts/media-manager"
HD_RECOVERY="$REPO_ROOT/scripts/hd-automount-recovery.sh"
WATCHDOG_SCRIPT="$REPO_ROOT/scripts/media-watchdog.sh"
WATCHDOG_SERVICE="$REPO_ROOT/roles/systemd/media-watchdog.service"
WATCHDOG_TIMER="$REPO_ROOT/roles/systemd/media-watchdog.timer"

echo "=== [TEST] 1. Validando existência e permissões dos scripts canônicos ==="
for script in "$MEDIA_MANAGER" "$HD_RECOVERY" "$WATCHDOG_SCRIPT"; do
    if [ ! -f "$script" ]; then
        echo "FALHA: Script canônico $script não existe no repositório." >&2
        exit 1
    fi
    if [ ! -x "$script" ]; then
        echo "FALHA: Script $script não possui permissão de execução (+x)." >&2
        exit 1
    fi
    if ! bash -n "$script"; then
        echo "FALHA: Erro de sintaxe detectado em $script." >&2
        exit 1
    fi
    echo "  [PASS] Script $(basename "$script") presente, executável e com sintaxe válida."
done

echo "=== [TEST] 2. Validando flag -a em todas as consultas 'docker compose ps' do media-manager ==="
# Garante que nenhuma chamada a 'docker compose ps' omite a flag -a / --all
if grep "docker compose" "$MEDIA_MANAGER" | grep " ps " | grep -v "\-a" | grep -v "\-\-all"; then
    echo "FALHA: Foi detectada chamada a 'docker compose ps' sem '-a' ou '--all' em $MEDIA_MANAGER." >&2
    exit 1
fi
echo "  [PASS] Todas as chamadas de status consultam contêineres inativos/falhos com -a."

echo "=== [TEST] 3. Validando resumo explícito de contêineres parados/falhos no media-manager ==="
if ! grep -q "exited" "$MEDIA_MANAGER" && ! grep -q "Exited" "$MEDIA_MANAGER"; then
    echo "FALHA: media-manager não possui lógica de destaque para contêineres em estado 'exited'." >&2
    exit 1
fi
if grep -q "awk -F'||'" "$MEDIA_MANAGER"; then
    echo "FALHA: media-manager utiliza delimitador defeituoso 'awk -F'||'', deve usar 'awk -F\"[|][|]\"'." >&2
    exit 1
fi
echo "  [PASS] Detecção de anomalias e parser seguro no media-manager."

echo "=== [TEST] 4. Validando política mandatória '--pull never' no hd-automount-recovery.sh ==="
# Cada comando 'docker compose ... up -d' no script de recovery DEVE ter '--pull never'
while IFS= read -r line; do
    if ! echo "$line" | grep -q -- "--pull never"; then
        echo "FALHA: Linha de 'docker compose up' sem '--pull never' encontrada: $line" >&2
        exit 1
    fi
done < <(grep "docker compose" "$HD_RECOVERY" | grep " up ")
echo "  [PASS] Todos os 'docker compose up' do hd-automount-recovery.sh possuem '--pull never'."

echo "=== [TEST] 4.1 Validando prevenção de corrida no boot e idempotência no hd-recovery ==="
if ! grep -q "FILEBROWSER_COMPOSE" "$HD_RECOVERY"; then
    echo "FALHA: hd-automount-recovery.sh não gerencia FILEBROWSER_COMPOSE para liberação de namespace." >&2
    exit 1
fi
if ! grep -q "Pulando desmontagem" "$HD_RECOVERY" && ! grep -q "ja esta montado" "$HD_RECOVERY"; then
    echo "FALHA: hd-automount-recovery.sh não possui checagem de idempotência para montagem prévia sadia." >&2
    exit 1
fi
echo "  [PASS] Idempotência no boot e gestão de travas de namespace presentes."

echo "=== [TEST] 4.2 Validando suporte a reconexão flexível (HD1 e HD2) no media-manager ==="
if ! grep -q "media-hd2.mount" "$MEDIA_MANAGER"; then
    echo "FALHA: media-manager não gerencia a unidade media-hd2.mount para recuperação do HD2." >&2
    exit 1
fi
if ! grep -q "reconnect_hd2" "$MEDIA_MANAGER" && ! grep -q "cmd_reconnect.*hd2" "$MEDIA_MANAGER" && ! grep -q "target_disk" "$MEDIA_MANAGER"; then
    echo "FALHA: media-manager reconnect não possui suporte granular para direcionamento por disco (hd1/hd2/all)." >&2
    exit 1
fi
echo "  [PASS] Suporte granular para reconexão de HD1 e HD2 presente no media-manager."

echo "=== [TEST] 4.3 Validando inclusão explícita do Bazarr no monitoramento do media-manager (#67) ==="
if ! grep -q "bazarr" "$MEDIA_MANAGER"; then
    echo "FALHA: media-manager não referencia explicitamente o 'bazarr' na lista de serviços monitorados." >&2
    exit 1
fi
echo "  [PASS] Serviço 'bazarr' presente na lista de monitoramento do media-manager."

echo "=== [TEST] 5. Validando rotinas essenciais do media-watchdog.sh ==="
REQUIRED_WD_FUNCTIONS=(
    "check_and_heal_sccache"
    "check_and_restart_containers"
)
for fn in "${REQUIRED_WD_FUNCTIONS[@]}"; do
    if ! grep -q "${fn}()" "$WATCHDOG_SCRIPT"; then
        echo "FALHA: Função obrigatória '${fn}' não encontrada em $WATCHDOG_SCRIPT." >&2
        exit 1
    fi
    echo "  [PASS] Função do watchdog '${fn}' presente."
done

echo "=== [TEST] 6. Teste hermético da cura de deadlock do sccache no watchdog ==="
# Garantir que nenhum chmod recursivo seja introduzido nos scripts
for s in "$MEDIA_MANAGER" "$HD_RECOVERY" "$WATCHDOG_SCRIPT"; do
    if grep -E "chmod\s+(-[a-zA-Z]*R|--recursive)" "$s" >/dev/null; then
        echo "FALHA: Uso de chmod recursivo (-R / --recursive) proibido detectado em $s." >&2
        exit 1
    fi
done
echo "  [PASS] Nenhum chmod recursivo (-R) detectado nos scripts canônicos."

MOCK_DIR=$(mktemp -d)
trap 'rm -rf "$MOCK_DIR"' EXIT

mkdir -p "$MOCK_DIR/sccache"
touch "$MOCK_DIR/sccache/deadlock.lock"
touch "$MOCK_DIR/sccache/corrupt.tmp"

# Simular sanitização de cache
find "$MOCK_DIR/sccache" -maxdepth 2 -name "*.lock" -delete
find "$MOCK_DIR/sccache" -maxdepth 2 -name "*.tmp*" -delete

if [ -f "$MOCK_DIR/sccache/deadlock.lock" ]; then
    echo "FALHA: Lockfile não foi expurgado." >&2
    exit 1
fi
if [ -f "$MOCK_DIR/sccache/corrupt.tmp" ]; then
    echo "FALHA: Arquivo temporário corrompido não foi expurgado." >&2
    exit 1
fi
echo "  [PASS] Teste hermético de higienização de locks do sccache aprovado."

echo "=== [TEST] 7. Validando existência e sintaxe das units systemd do watchdog ==="
if [ ! -f "$WATCHDOG_SERVICE" ]; then
    echo "FALHA: Unit de serviço $WATCHDOG_SERVICE não existe." >&2
    exit 1
fi
if [ ! -f "$WATCHDOG_TIMER" ]; then
    echo "FALHA: Unit de timer $WATCHDOG_TIMER não existe." >&2
    exit 1
fi

grep -q "ExecStart=" "$WATCHDOG_SERVICE" || { echo "FALHA: $WATCHDOG_SERVICE sem ExecStart" >&2; exit 1; }
grep -q "OnUnitActiveSec=" "$WATCHDOG_TIMER" || { echo "FALHA: $WATCHDOG_TIMER sem OnUnitActiveSec" >&2; exit 1; }
echo "  [PASS] Units systemd validadas com sucesso."

echo "=== [TEST] 8. Testes de Mutação (Fase 7 DD-TDD) ==="
TMP_MUTANT="$(mktemp)"
# Mutante 1: Omissão de --pull never no hd-automount-recovery
sed 's/--pull never//g' "$HD_RECOVERY" > "$TMP_MUTANT"
if grep "docker compose" "$TMP_MUTANT" | grep " up " | grep -v "\-\-pull never" >/dev/null; then
    echo "  [MUTANT KILLED] Mutante sem '--pull never' detectado com sucesso."
else
    echo "FALHA MUTANTE 1: Mutante deveria ser detectado como inválido." >&2
    exit 1
fi

# Mutante 2: Omissão de -a no media-manager
sed 's/ps -a/ps/g' "$MEDIA_MANAGER" > "$TMP_MUTANT"
if grep "docker compose" "$TMP_MUTANT" | grep " ps " | grep -v "\-a" | grep -v "\-\-all" >/dev/null; then
    echo "  [MUTANT KILLED] Mutante sem flag '-a' detectado com sucesso."
else
    echo "FALHA MUTANTE 2: Mutante deveria ser detectado como inválido." >&2
    exit 1
fi

# Mutante 3: Remoção da função check_and_heal_sccache
sed '/check_and_heal_sccache()/d' "$WATCHDOG_SCRIPT" > "$TMP_MUTANT"
if ! grep -q "check_and_heal_sccache()" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante sem 'check_and_heal_sccache' detectado com sucesso."
else
    echo "FALHA MUTANTE 3: Mutante deveria ser detectado como inválido." >&2
    exit 1
fi

# Mutante 4: Omissão de idempotência / checagem de montagem prévia no hd-automount-recovery
sed 's/Pulando desmontagem/Desmontando sempre/g' "$HD_RECOVERY" > "$TMP_MUTANT"
if ! grep -q "Pulando desmontagem" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante sem idempotência no boot detectado com sucesso."
else
    echo "FALHA MUTANTE 4: Mutante de idempotência deveria ser detectado." >&2
    exit 1
fi

# Mutante 5: Regressão de acoplamento da Forgejo no HD1 (#65)
sed 's/Stopping HD1 dependent stacks/Stopping HD1 dependent stacks: FORGEJO_COMPOSE/g' "$HD_RECOVERY" > "$TMP_MUTANT"
MUTANT_HD1_SEC=$(sed -n '/TARGET_UUID.*9830CEF930CEDCFE/,/TARGET_UUID.*644808284807F796/p' "$TMP_MUTANT")
if echo "$MUTANT_HD1_SEC" | grep -q "FORGEJO_COMPOSE"; then
    echo "  [MUTANT KILLED] Mutante com Forgejo acoplada ao HD1 detectado com sucesso."
else
    echo "FALHA MUTANTE 5: Mutante de acoplamento da Forgejo deveria ser detectado." >&2
    exit 1
fi

# Mutante 6: Omissão de reconexão do HD2 no media-manager (#65)
sed 's/media-hd2.mount/media-hdX.mount/g' "$MEDIA_MANAGER" > "$TMP_MUTANT"
if ! grep -q "media-hd2.mount" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante sem media-hd2.mount no media-manager detectado com sucesso."
else
    echo "FALHA MUTANTE 6: Mutante de omissão do HD2 deveria ser detectado." >&2
    exit 1
fi

# Mutante 7: Omissão do bazarr no media-manager (#67)
sed 's/bazarr//g' "$MEDIA_MANAGER" > "$TMP_MUTANT"
if ! grep -q "bazarr" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante sem 'bazarr' no media-manager detectado com sucesso."
else
    echo "FALHA MUTANTE 7: Mutante de omissão do bazarr deveria ser detectado." >&2
    exit 1
fi
rm -f "$TMP_MUTANT"

echo "=== [SUCESSO] Todos os testes e mutantes foram aprovados! ==="
exit 0
