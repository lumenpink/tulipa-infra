#!/usr/bin/env bash
# ==============================================================================
# TESTE: Injeção de no_proxy no Forgejo Runner (#59)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SPEC_FILE="$REPO_ROOT/docs/specs/59-runner-no-proxy.md"
RUNNER_CONFIG="$REPO_ROOT/obizero/stacks/forgejo-runner/config.yaml.example"

FAILED=0

echo "==> Executando testes de validação de no_proxy no Forgejo Runner (#59)..."

# 1. Validar existência dos arquivos
if [[ ! -f "$SPEC_FILE" ]]; then
    echo "FALHA: Arquivo de especificação $SPEC_FILE não encontrado."
    FAILED=1
fi

if [[ ! -f "$RUNNER_CONFIG" ]]; then
    echo "FALHA: Arquivo $RUNNER_CONFIG não encontrado."
    FAILED=1
fi

if [ "$FAILED" -ne 0 ]; then
    echo "❌ Erro: Arquivos obrigatórios ausentes."
    exit 1
fi

echo "OK: Arquivos de especificação e configuração presentes."

# 2. Validar injeção de no_proxy (minúsculo)
echo -n "-> Verificando diretiva no_proxy em container.options... "
EXPECTED_NO_PROXY="-e no_proxy=localhost,127.0.0.1,gambi.2lp.in,crates.2lp.in"
if grep -qF "$EXPECTED_NO_PROXY" "$RUNNER_CONFIG"; then
    echo "OK: no_proxy presente e correto."
else
    echo "FALHA: $EXPECTED_NO_PROXY ausente em $RUNNER_CONFIG."
    FAILED=1
fi

# 3. Validar injeção de NO_PROXY (maiúsculo)
echo -n "-> Verificando diretiva NO_PROXY em container.options... "
EXPECTED_NO_PROXY_UPPER="-e NO_PROXY=localhost,127.0.0.1,gambi.2lp.in,crates.2lp.in"
if grep -qF "$EXPECTED_NO_PROXY_UPPER" "$RUNNER_CONFIG"; then
    echo "OK: NO_PROXY presente e correto."
else
    echo "FALHA: $EXPECTED_NO_PROXY_UPPER ausente em $RUNNER_CONFIG."
    FAILED=1
fi

# 4. Validar que 127.0.0.1, localhost, gambi.2lp.in e crates.2lp.in estão contemplados
for target in "127.0.0.1" "localhost" "gambi.2lp.in" "crates.2lp.in"; do
    if ! grep -qF "$target" "$RUNNER_CONFIG"; then
        echo "FALHA: Alvo $target ausente da configuração de proxy."
        FAILED=1
    fi
done

if [ "$FAILED" -ne 0 ]; then
    echo "❌ Erro: Falha nas validações de no_proxy."
    exit 1
fi

# ==============================================================================
# MUTAÇÃO: Garantir que a omissão de 127.0.0.1 ou dos domínios gera falha
# ==============================================================================
echo "=== [MUTAÇÃO] Testando sensibilidade contra omissão de 127.0.0.1 no no_proxy ==="
TMP_MUTATION=$(mktemp)
grep -v "no_proxy" "$RUNNER_CONFIG" | grep -v "NO_PROXY" > "$TMP_MUTATION"
if ! grep -qF "127.0.0.1" "$TMP_MUTATION" && ! grep -qF "crates.2lp.in" "$TMP_MUTATION"; then
    echo "✓ Mutante (remoção de no_proxy e NO_PROXY) capturado com precisão."
else
    echo "FALHA: Mutante não detectado."
    rm -f "$TMP_MUTATION"
    exit 1
fi
rm -f "$TMP_MUTATION"

echo "================================================================="
echo "SUCESSO: Todos os testes de injeção de no_proxy foram aprovados!"
exit 0
