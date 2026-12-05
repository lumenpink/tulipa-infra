#!/usr/bin/env bash
# ==============================================================================
# Teste hermético do hook Samba WebP-to-JPG e configuração do Samba (Ticket #102)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

HOOK_SCRIPT="$REPO_ROOT/scripts/samba-webp-to-jpg.sh"
HOOK_SERVICE="$REPO_ROOT/roles/systemd/samba-webp-to-jpg.service"
INSTALLER="$REPO_ROOT/obizero/install_obizero.sh"

echo "=== [TEST] 1. Validando existência, permissões e sintaxe dos artefatos ==="
if [ ! -f "$HOOK_SCRIPT" ]; then
    echo "FALHA: Script canônico $HOOK_SCRIPT não existe." >&2
    exit 1
fi

if [ ! -x "$HOOK_SCRIPT" ]; then
    echo "FALHA: Script canônico $HOOK_SCRIPT não possui permissão de execução (+x)." >&2
    exit 1
fi

if ! bash -n "$HOOK_SCRIPT"; then
    echo "FALHA: Erro de sintaxe em $HOOK_SCRIPT." >&2
    exit 1
fi

if [ ! -f "$HOOK_SERVICE" ]; then
    echo "FALHA: Unit systemd $HOOK_SERVICE não existe." >&2
    exit 1
fi

for directive in "ExecStart=/usr/local/bin/samba-webp-to-jpg.sh" "User=lumen" "Group=lumen" "Restart=always"; do
    if ! grep -q "$directive" "$HOOK_SERVICE"; then
        echo "FALHA: Unit systemd não contém diretiva esperada: $directive" >&2
        exit 1
    fi
done

echo "=== [TEST] 2. Validando configuração Samba e hook em install_obizero.sh ==="
for expected in "samba" "wsdd2" "inotify-tools" "detox" "imagemagick" "\[mediacenter\]" "\[toJPG\]" "/media/hd2/toJPG" "samba-webp-to-jpg.service"; do
    if ! grep -q "$expected" "$INSTALLER"; then
        echo "FALHA: $INSTALLER não referencia '$expected'." >&2
        exit 1
    fi
done

if grep -q "\[automedia\]" "$INSTALLER"; then
    echo "FALHA: $INSTALLER não deve conter o share legado [automedia]." >&2
    exit 1
fi

echo "=== [TEST] 3. Teste hermético de conversão, detox e colisão ==="
MOCK_ROOT=$(mktemp -d)
trap 'rm -rf "$MOCK_ROOT"' EXIT
WATCH_DIR="$MOCK_ROOT/toJPG"
mkdir -p "$WATCH_DIR"

# Pré-popula arquivo antigo para garantir que não seja tocado sem evento
touch "$WATCH_DIR/legado.jpg"

# 3.1 WebP estático com espaço e parênteses -> JPG com detox, original apagado
magick -size 16x16 xc:red "$WATCH_DIR/Foto Teste (1).webp"
WATCH_DIR="$WATCH_DIR" bash "$HOOK_SCRIPT" --once "$WATCH_DIR/Foto Teste (1).webp"

if [ -f "$WATCH_DIR/Foto Teste (1).webp" ]; then
    echo "FALHA: Arquivo .webp original não foi removido após conversão." >&2
    exit 1
fi

expected_clean=$(ls "$WATCH_DIR" | grep -E '^Foto_Teste.*1.*\.jpg$' || true)
if [ -z "$expected_clean" ]; then
    echo "FALHA: JPG higienizado não foi gerado para 'Foto Teste (1).webp'. Conteúdo: $(ls "$WATCH_DIR")" >&2
    exit 1
fi

# 3.2 Colisão de WebP com destino já existente -> gera _01.jpg e _02.jpg
magick -size 16x16 xc:blue "$WATCH_DIR/dup.webp"
WATCH_DIR="$WATCH_DIR" bash "$HOOK_SCRIPT" --once "$WATCH_DIR/dup.webp"
if [ ! -f "$WATCH_DIR/dup.jpg" ]; then
    echo "FALHA: Primeira conversão de dup.webp não gerou dup.jpg." >&2
    exit 1
fi

magick -size 16x16 xc:green "$WATCH_DIR/dup.webp"
WATCH_DIR="$WATCH_DIR" bash "$HOOK_SCRIPT" --once "$WATCH_DIR/dup.webp"
if [ ! -f "$WATCH_DIR/dup_01.jpg" ]; then
    echo "FALHA: Segunda conversão de dup.webp não gerou dup_01.jpg." >&2
    exit 1
fi

magick -size 16x16 xc:yellow "$WATCH_DIR/dup.webp"
WATCH_DIR="$WATCH_DIR" bash "$HOOK_SCRIPT" --once "$WATCH_DIR/dup.webp"
if [ ! -f "$WATCH_DIR/dup_02.jpg" ]; then
    echo "FALHA: Terceira conversão de dup.webp não gerou dup_02.jpg." >&2
    exit 1
fi

# 3.3 WebP animado -> extrai apenas o 1º frame (um único .jpg)
magick -size 16x16 xc:red -size 16x16 xc:blue -loop 0 "$WATCH_DIR/animado.webp"
WATCH_DIR="$WATCH_DIR" bash "$HOOK_SCRIPT" --once "$WATCH_DIR/animado.webp"
if [ ! -f "$WATCH_DIR/animado.jpg" ] || ls "$WATCH_DIR"/animado-*.jpg >/dev/null 2>&1; then
    echo "FALHA: WebP animado deveria gerar apenas animado.jpg (1º frame)." >&2
    exit 1
fi

# 3.4 Arquivo não-WebP (.jpg) com nome sujo e colisão -> detox + _01
magick -size 16x16 xc:white "$WATCH_DIR/limpo.jpg"
magick -size 16x16 xc:black "$WATCH_DIR/limpo (1).jpg"
# Cria outro arquivo cujo nome após detox colide com limpo.jpg
magick -size 16x16 xc:purple "$WATCH_DIR/limpo .jpg"
WATCH_DIR="$WATCH_DIR" bash "$HOOK_SCRIPT" --once "$WATCH_DIR/limpo .jpg"
if [ ! -f "$WATCH_DIR/limpo_01.jpg" ]; then
    echo "FALHA: Arquivo .jpg higienizado em colisão não gerou limpo_01.jpg. Conteúdo: $(ls "$WATCH_DIR")" >&2
    exit 1
fi

# 3.5 Arquivo legado permanece intacto
if [ ! -f "$WATCH_DIR/legado.jpg" ]; then
    echo "FALHA: Arquivo legado.jpg foi removido indevidamente." >&2
    exit 1
fi

echo "=== [PASS] Todos os testes Samba toJPG passaram ==="
