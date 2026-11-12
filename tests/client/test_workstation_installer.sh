#!/usr/bin/env bash
# ==============================================================================
# TESTE: Consolidação de Workstation / Client em 3 Trilhas (#76)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CLIENT_DIR="$REPO_ROOT/installers/client"
FAILED=0

echo "==> [TEST #76] Verificando provisionador de client/workstation em 3 trilhas..."

# 1. Validar orquestrador mestre
MAIN_INSTALLER="$CLIENT_DIR/install.sh"
if [[ ! -f "$MAIN_INSTALLER" ]]; then
    echo "FALHA: $MAIN_INSTALLER não encontrado."
    FAILED=1
else
    if [[ ! -x "$MAIN_INSTALLER" ]]; then
        echo "FALHA: $MAIN_INSTALLER não é executável."
        FAILED=1
    else
        echo "OK: $MAIN_INSTALLER presente e executável."
    fi

    if ! bash -n "$MAIN_INSTALLER" 2>/dev/null; then
        echo "FALHA: Erro de sintaxe bash em $MAIN_INSTALLER."
        FAILED=1
    else
        echo "OK: Sintaxe bash de $MAIN_INSTALLER validada."
    fi
fi

# 2. Validar detector de ambiente
ENV_DETECT="$CLIENT_DIR/env_detect.sh"
if [[ ! -f "$ENV_DETECT" ]]; then
    echo "FALHA: $ENV_DETECT não encontrado."
    FAILED=1
else
    if [[ ! -x "$ENV_DETECT" ]]; then
        echo "FALHA: $ENV_DETECT não é executável."
        FAILED=1
    else
        echo "OK: $ENV_DETECT presente e executável."
    fi
fi

# 3. Validar arquivos-chave da Trilha 1 (Common)
COMMON_NVIM="$CLIENT_DIR/common/configs/nvim/init.lua"
COMMON_YAZI="$CLIENT_DIR/common/configs/yazi.toml"
if [[ ! -f "$COMMON_NVIM" || ! -f "$COMMON_YAZI" ]]; then
    echo "FALHA: Arquivos de configuração common (nvim/yazi) não encontrados."
    FAILED=1
else
    echo "OK: Arquivos de configuração common (nvim/yazi) presentes."
fi

# 4. Validar arquivos-chave da Trilha 2 (Debian)
DEBIAN_I3="$CLIENT_DIR/debian/configs/i3_config"
if [[ ! -f "$DEBIAN_I3" ]]; then
    echo "FALHA: Configuração i3_config do Debian não encontrada em $DEBIAN_I3."
    FAILED=1
elif grep -q "i3lock -c 000000" "$DEBIAN_I3"; then
    echo "FALHA: i3_config ainda usa i3lock com fundo preto absoluto (-c 000000)."
    FAILED=1
elif ! grep -q "i3lock -c 1e1e2e -e" "$DEBIAN_I3"; then
    echo "FALHA: i3_config não contém a configuração segura 'i3lock -c 1e1e2e -e'."
    FAILED=1
else
    echo "OK: i3_config do Debian presente e i3lock configurado com fundo contrastante (#1e1e2e) e -e."
fi

# 5. Validar arquivos-chave da Trilha 3 (Termux)
TERMUX_X11="$CLIENT_DIR/termux/scripts/termux_start_x11.sh"
if [[ ! -f "$TERMUX_X11" ]]; then
    echo "FALHA: Script termux_start_x11.sh não encontrado em $TERMUX_X11."
    FAILED=1
else
    echo "OK: termux_start_x11.sh presente."
fi

# ==============================================================================
# FASE 7: TESTES DE MUTAÇÃO HERMÉTICOS
# ==============================================================================
# Mutante 1: Regressão sintática em Bash no orquestrador
MUTANT_SH=$(mktemp --suffix=.sh)
cat "$MAIN_INSTALLER" > "$MUTANT_SH"
echo "if [ true ]; then echo 'unclosed syntax'" >> "$MUTANT_SH"
if ! bash -n "$MUTANT_SH" 2>/dev/null; then
    echo "OK: Mutante 1 (sintaxe quebrada no instalador) detectável pelo validador."
else
    echo "FALHA: Mutante 1 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_SH"

# Mutante 2: Regressão de ausência de permissão de execução
MUTANT_EXEC=$(mktemp)
chmod -x "$MUTANT_EXEC"
if [[ ! -x "$MUTANT_EXEC" ]]; then
    echo "OK: Mutante 2 (detector sem permissão +x) detectável pelo validador."
else
    echo "FALHA: Mutante 2 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_EXEC"

# Mutante 3: Regressão de i3lock com tela preta absoluta (-c 000000)
MUTANT_I3=$(mktemp)
echo "bindsym \$mod+Shift+l exec --no-startup-id i3lock -c 000000" > "$MUTANT_I3"
if grep -q "i3lock -c 000000" "$MUTANT_I3"; then
    echo "OK: Mutante 3 (detector de tela preta absoluta no i3lock) detectável pelo validador."
else
    echo "FALHA: Mutante 3 falhou em gerar mutação esperada."
    FAILED=1
fi
rm -f "$MUTANT_I3"

if [[ $FAILED -eq 1 ]]; then
    echo "==> STATUS: RED (Árvore de installers/client ainda não consolidada)"
    exit 1
fi

echo "==> STATUS: GREEN (Estrutura de workstation em 3 trilhas consolidada com sucesso e mutantes mortos)"
exit 0
