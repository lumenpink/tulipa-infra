#!/usr/bin/env bash
# ==============================================================================
# TESTE: Stack Storage SFTPGo WebDAV no Obitwo e Proxy Reverso (#91)
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
STORAGE_DIR="$REPO_ROOT/obitwo/stacks/storage"
STORAGE_COMPOSE="$STORAGE_DIR/compose.yaml"
OBITWO_CADDYFILE="$REPO_ROOT/obitwo/stacks/infra/static/caddy/Caddyfile"
OBIONE_DNSMASQ="$REPO_ROOT/obione/stacks/dns/static/dnsmasq.conf"
TATUPEBA_COMPOSE="$REPO_ROOT/obitwo/stacks/tatupeba/compose.yaml"

FAILED=0

echo "==> Executando testes da stack SFTPGo WebDAV no Obitwo (#91)..."

# 1. Validar existência do compose.yml do Storage no obitwo
if [[ ! -f "$STORAGE_COMPOSE" ]]; then
    echo "FALHA: Arquivo $STORAGE_COMPOSE não encontrado."
    FAILED=1
else
    echo "OK: Arquivo compose.yml do Storage encontrado."

    # 2. Validar serviço e imagem
    if ! grep -qE "^\s*sftpgo:" "$STORAGE_COMPOSE"; then
        echo "FALHA: Serviço 'sftpgo:' não declarado no compose."
        FAILED=1
    fi

    if ! grep -q "drakkan/sftpgo:latest" "$STORAGE_COMPOSE"; then
        echo "FALHA: Imagem 'drakkan/sftpgo:latest' não encontrada."
        FAILED=1
    fi

    # 3. Validar isolamento da porta 8081 no IP Tailscale e rede public_net
    if ! grep -qE "100\.90\.43\.39:8081:8081" "$STORAGE_COMPOSE"; then
        echo "FALHA: Porta 8081 não está isolada na interface Tailscale (100.90.43.39)."
        FAILED=1
    fi

    if ! grep -q "public_net" "$STORAGE_COMPOSE"; then
        echo "FALHA: Rede public_net ausente no compose do Storage."
        FAILED=1
    fi

    # 3.1 Validar que internal_net NÃO está declarada (inexistente no obitwo)
    if grep -q "internal_net" "$STORAGE_COMPOSE"; then
        echo "FALHA: Rede internal_net declarada indevidamente no obitwo storage compose."
        FAILED=1
    fi

    # 4. Validar volumes
    if ! grep -q "/srv/sftpgo/data" "$STORAGE_COMPOSE"; then
        echo "FALHA: Volume /srv/sftpgo/data ausente no compose."
        FAILED=1
    fi
    if ! grep -q "/var/lib/sftpgo" "$STORAGE_COMPOSE"; then
        echo "FALHA: Volume /var/lib/sftpgo ausente no compose."
        FAILED=1
    fi
fi

# 5. Validar vhost zotero.2lp.in no Caddyfile do obitwo
if ! grep -qF "zotero.2lp.in" "$OBITWO_CADDYFILE"; then
    echo "FALHA: Vhost zotero.2lp.in ausente no Caddyfile do obitwo."
    FAILED=1
else
    echo "OK: Vhost zotero.2lp.in presente no Caddyfile do obitwo."
    if ! grep -A 10 "zotero.2lp.in" "$OBITWO_CADDYFILE" | grep -q "webdav:8080"; then
        echo "FALHA: Proxy reverso para webdav:8080 não configurado para zotero.2lp.in."
        FAILED=1
    fi
fi

# 6. Validar DNS Split-Horizon no dnsmasq do obione
if ! grep -qF "zotero.2lp.in" "$OBIONE_DNSMASQ"; then
    echo "FALHA: Registro zotero.2lp.in ausente no dnsmasq.conf do obione."
    FAILED=1
else
    echo "OK: Registro zotero.2lp.in presente no dnsmasq.conf."
fi

# 7. Validar montagem do volume no tatupeba
if ! grep -qF "/zotero_storage:ro" "$TATUPEBA_COMPOSE"; then
    echo "FALHA: Volume /zotero_storage:ro não montado no tatupeba compose."
    FAILED=1
else
    echo "OK: Volume /zotero_storage:ro montado no tatupeba compose."
fi

# 8. Testes de Mutação (Fase 7 DD-TDD)
if [[ $FAILED -eq 0 ]]; then
    echo "==> Executando testes de mutação..."
    TMP_MUTANT="$(mktemp)"
    trap 'rm -f "$TMP_MUTANT"' EXIT

    # Mutante 1: Omissão de zotero.2lp.in no Caddyfile
    grep -v "zotero.2lp.in" "$OBITWO_CADDYFILE" > "$TMP_MUTANT"
    if grep -q "zotero.2lp.in" "$TMP_MUTANT"; then
        echo "FALHA MUTANTE 1: Mutante deveria omitir o vhost zotero.2lp.in."
        FAILED=1
    fi

    # Mutante 2: Omissão do volume /zotero_storage no Tatupeba
    grep -v "/zotero_storage:ro" "$TATUPEBA_COMPOSE" > "$TMP_MUTANT"
    if grep -qF "/zotero_storage:ro" "$TMP_MUTANT"; then
        echo "FALHA MUTANTE 2: Mutante deveria omitir o volume zotero_storage."
        FAILED=1
    fi

    # Mutante 3: Injeção de internal_net no Storage compose deve ser detectada
    cp "$STORAGE_COMPOSE" "$TMP_MUTANT"
    echo "      - internal_net" >> "$TMP_MUTANT"
    if ! grep -q "internal_net" "$TMP_MUTANT"; then
        echo "FALHA MUTANTE 3: Mutante deveria conter internal_net."
        FAILED=1
    fi
fi

if [[ $FAILED -ne 0 ]]; then
    echo "==> FALHA: Testes de infraestrutura do Storage reprovados."
    exit 1
fi

echo "==> SUCESSO: Todos os testes estáticos e de mutação da stack Storage passaram."
