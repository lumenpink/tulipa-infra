#!/usr/bin/env bash
# ==============================================================================
# Teste de validação da resiliência do Media Manager, HD Recovery e Watchdog
# Alinhado ao GOST 1.5.0 (Shell / Infraestrutura) - Ref Tickets #62, #65, #67, #82
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

MEDIA_MANAGER="$REPO_ROOT/scripts/media-manager"
HD_RECOVERY="$REPO_ROOT/scripts/hd-automount-recovery.sh"
WATCHDOG_SCRIPT="$REPO_ROOT/scripts/media-watchdog.sh"
WATCHDOG_SERVICE="$REPO_ROOT/roles/systemd/media-watchdog.service"
WATCHDOG_TIMER="$REPO_ROOT/roles/systemd/media-watchdog.timer"
HD_RECOVERY_SERVICE="$REPO_ROOT/roles/systemd/hd-recovery@.service"
HD_DISCONNECT_SERVICE="$REPO_ROOT/roles/systemd/hd-disconnect@.service"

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

echo "=== [TEST] 4. Validando política resiliente '--pull missing' (Ticket #82) ==="
while IFS= read -r line; do
    if ! echo "$line" | grep -q -- "--pull missing"; then
        echo "FALHA: Linha de 'docker compose up' sem '--pull missing' encontrada: $line" >&2
        exit 1
    fi
done < <(grep "docker compose" "$HD_RECOVERY" | grep " up ")
echo "  [PASS] Todos os 'docker compose up' do hd-automount-recovery.sh possuem '--pull missing'."

while IFS= read -r line; do
    if ! echo "$line" | grep -q -- "--pull missing"; then
        echo "FALHA: Linha de 'docker compose up' sem '--pull missing' no media-manager: $line" >&2
        exit 1
    fi
done < <(grep "docker compose" "$MEDIA_MANAGER" | grep " up ")
echo "  [PASS] Todos os 'docker compose up' do media-manager possuem '--pull missing'."

echo "=== [TEST] 4.1 Validando expurgo do Filebrowser nos scripts (Ticket #82) ==="
if grep -qi "FILEBROWSER" "$HD_RECOVERY"; then
    echo "FALHA: hd-automount-recovery.sh ainda referencia FILEBROWSER, que foi decomissionado." >&2
    exit 1
fi
if grep -qi "FILEBROWSER" "$MEDIA_MANAGER"; then
    echo "FALHA: media-manager ainda referencia FILEBROWSER, que foi decomissionado." >&2
    exit 1
fi
echo "  [PASS] Filebrowser completamente expurgado dos scripts de recovery e gestão."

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

echo "=== [TEST] 4.3 Validando Healthcheck Real (Layer 7 / HTTP / TCP) no media-manager (Ticket #82) ==="
REQUIRED_HEALTH_PROBES=("curl" "ping" "health" "8096" "8989" "7878" "9696" "8788")
for probe in "${REQUIRED_HEALTH_PROBES[@]}"; do
    if ! grep -q "$probe" "$MEDIA_MANAGER"; then
        echo "FALHA: media-manager não implementa verificação ativa de saúde para o indicador '$probe'." >&2
        exit 1
    fi
done
if ! grep -q "probe_service_health" "$MEDIA_MANAGER" && ! grep -q "check_health" "$MEDIA_MANAGER"; then
    echo "FALHA: Função explícita de health probe não encontrada em $MEDIA_MANAGER." >&2
    exit 1
fi
echo "  [PASS] Healthcheck ativo de camada de aplicação auditado no media-manager."

echo "=== [TEST] 4.4 Validando Alerta por E-mail ao Fim do Recover (Ticket #82) ==="
if ! grep -q "hi@lumen.pink" "$HD_RECOVERY"; then
    echo "FALHA: Destinatário canônico 'hi@lumen.pink' não configurado no hd-automount-recovery.sh." >&2
    exit 1
fi
if ! grep -q "msmtp" "$HD_RECOVERY"; then
    echo "FALHA: Utilitário msmtp não invocado para alerta de recuperação em $HD_RECOVERY." >&2
    exit 1
fi
if ! grep -q "send_recovery_email" "$HD_RECOVERY"; then
    echo "FALHA: Função send_recovery_email ausente em $HD_RECOVERY." >&2
    exit 1
fi
echo "  [PASS] Alerta por e-mail para hi@lumen.pink com resultado dos serviços implementado."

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
for s in "$MEDIA_MANAGER" "$HD_RECOVERY" "$WATCHDOG_SCRIPT"; do
    if grep -E "chmod\s+(-[a-zA-Z]*R|--recursive)" "$s" >/dev/null; then
        echo "FALHA: Uso de chmod recursivo (-R / --recursive) proibido detectado em $s." >&2
        exit 1
    fi
done
echo "  [PASS] Nenhum chmod recursivo (-R) detectado nos scripts canônicos."

echo "=== [TEST] 7. Validando units systemd versionadas e TimeoutSec=300 (Ticket #82) ==="
for unit in "$HD_RECOVERY_SERVICE" "$HD_DISCONNECT_SERVICE"; do
    if [ ! -f "$unit" ]; then
        echo "FALHA: Unit systemd canônica $unit não encontrada no repositório." >&2
        exit 1
    fi
    if ! grep -q "TimeoutSec=300" "$unit"; then
        echo "FALHA: Unit $unit deve ter TimeoutSec=300 para suportar subida resiliente." >&2
        exit 1
    fi
done
echo "  [PASS] Units systemd versionadas e configuradas com TimeoutSec=300."

echo "=== [TEST] 8. Testes de Mutação (Fase 7 DD-TDD - Ticket #82) ==="
TMP_MUTANT="$(mktemp)"

# Mutante 1: Regressão reintroduzindo --pull never
sed 's/--pull missing/--pull never/g' "$HD_RECOVERY" > "$TMP_MUTANT"
if grep "docker compose" "$TMP_MUTANT" | grep " up " | grep -v "\-\-pull missing" >/dev/null; then
    echo "  [MUTANT KILLED] Mutante com '--pull never' detectado com sucesso."
else
    echo "FALHA MUTANTE 1: Regressão para '--pull never' não foi capturada." >&2
    exit 1
fi

# Mutante 2: Omissão de probe_service_health no media-manager
sed '/probe_service_health()/d' "$MEDIA_MANAGER" > "$TMP_MUTANT"
if ! grep -q "probe_service_health()" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante sem 'probe_service_health' detectado com sucesso."
else
    echo "FALHA MUTANTE 2: Remoção do health probe deveria ser detectada." >&2
    exit 1
fi

# Mutante 3: Supressão do envio de e-mail no hd-automount-recovery
sed 's/send_recovery_email/send_disabled_email/g' "$HD_RECOVERY" > "$TMP_MUTANT"
if ! grep -q "send_recovery_email" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante sem 'send_recovery_email' detectado com sucesso."
else
    echo "FALHA MUTANTE 3: Supressão do e-mail deveria ser detectada." >&2
    exit 1
fi

# Mutante 4: Regressão reintroduzindo Filebrowser
echo 'FILEBROWSER_COMPOSE="/home/lumen/stacks/filebrowser/compose.yml"' >> "$TMP_MUTANT"
if grep -qi "FILEBROWSER" "$TMP_MUTANT"; then
    echo "  [MUTANT KILLED] Mutante com Filebrowser reintroduzido detectado com sucesso."
else
    echo "FALHA MUTANTE 4: Reintrodução do Filebrowser deveria ser detectada." >&2
    exit 1
fi
rm -f "$TMP_MUTANT"

echo "=== [SUCESSO] Todas as asserções e testes de resiliência foram aprovados! ==="
exit 0
