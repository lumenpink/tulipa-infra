#!/usr/bin/env bash
set -euo pipefail

# Script de Gerenciamento Cifrado de Segredos Pessoais (Backup & Restore Simétrico)

# Validar dependências básicas
for cmd in gpg tar; do
    if ! command -v "$cmd" &>/dev/null; then
        echo "Erro: O utilitário '$cmd' não está instalado." >&2
        echo "No Debian instale com: sudo apt install $cmd" >&2
        echo "No Termux instale com: pkg install $cmd" >&2
        exit 1
    fi
done

DEFAULT_BACKUP_FILE="${HOME}/secrets_backup.gpg"
TMP_DIR="${TMPDIR:-/tmp}"
mkdir -p "$TMP_DIR" 2>/dev/null || true

MODE="backup"
TARGET_SOURCE=""
PASSPHRASE=""
OUT_FILE="$DEFAULT_BACKUP_FILE"

usage() {
    cat <<EOF
Uso: $0 [OPÇÕES]

Opções:
  -b, --backup [CAMINHO]    Cria o backup dos segredos cifrados em [CAMINHO] (Padrão: ~/secrets_backup.gpg)
  -r, --restore TARGET      Restaura os segredos de um arquivo local ou URL HTTPS (ex: -r ~/secrets_backup.gpg ou -r https://...)
  -p, --passphrase SENHA    Senha para cifrar/decifrar (se omitida, será solicitada interativamente)
  -h, --help                Exibe esta ajuda

Exemplos:
  $0 -b                     # Cria o backup em ~/secrets_backup.gpg
  $0 -b ~/meus_segredos.gpg # Cria backup em arquivo específico
  $0 -r ~/secrets_backup.gpg # Restaura a partir de arquivo local
  $0 -r https://meusite.com/secrets_backup.gpg -p "minha_senha" # Restaura via URL com senha
EOF
    exit 0
}

# Parsing de argumentos
while [[ $# -gt 0 ]]; do
    case "$1" in
        -b|--backup)
            MODE="backup"
            if [[ $# -gt 1 && ! "$2" =~ ^- ]]; then
                OUT_FILE="$2"
                shift
            fi
            shift
            ;;
        -r|--restore)
            MODE="restore"
            if [[ $# -gt 1 && ! "$2" =~ ^- ]]; then
                TARGET_SOURCE="$2"
                shift
            else
                echo "Erro: O parâmetro -r/--restore exige um arquivo ou URL." >&2
                exit 1
            fi
            shift
            ;;
        -p|--passphrase)
            if [[ $# -gt 1 ]]; then
                PASSPHRASE="$2"
                shift
            else
                echo "Erro: O parâmetro -p/--passphrase exige uma senha." >&2
                exit 1
            fi
            shift
            ;;
        -h|--help)
            usage
            ;;
        *)
            echo "Opção desconhecida: $1" >&2
            usage
            ;;
    esac
done

# Solicita senha interativa se não foi fornecida via CLI
get_passphrase() {
    if [ -z "$PASSPHRASE" ]; then
        echo -n "Digite a senha de cifragem/decifragem: "
        read -s PASSPHRASE
        echo ""
        if [ -z "$PASSPHRASE" ]; then
            echo "Erro: A senha não pode ser vazia." >&2
            exit 1
        fi
    fi
}

# Lista de arquivos e diretórios confidenciais a serem salvos/restaurados
# Lista de arquivos e diretórios confidenciais a serem salvos/restaurados
SECRET_ITEMS=(
    ".env"
    ".ssh"
    ".gnupg"
    ".gitconfig"
    ".config/git"
    ".gitcredentials"
    ".notmuch-config"
    ".netrc"
    ".bashrc_local"
    ".mbsyncrc"
    ".msmtprc"
    ".config/aerc/accounts.conf"
    ".config/aerc/binds.conf"
)

if [ "$MODE" = "backup" ]; then
    echo "=== Criando Backup Cifrado de Segredos ==="
    get_passphrase

    TMP_TAR="${TMP_DIR}/secrets_archive.tar"
    rm -f "$TMP_TAR"

    EXISTING_ITEMS=()
    for item in "${SECRET_ITEMS[@]}"; do
        if [ -e "${HOME}/${item}" ]; then
            EXISTING_ITEMS+=("$item")
            echo " [+] Incluindo: ~/${item}"
        fi
    done

    # Varrer dinamicamente todas as keystores e credenciais em ~/.android e ~/.keystores
    for dir in ".android" ".keystores"; do
        if [ -d "${HOME}/${dir}" ]; then
            while IFS= read -r file; do
                [ -z "$file" ] && continue
                rel="${file#$HOME/}"
                EXISTING_ITEMS+=("$rel")
                echo " [+] Incluindo chave/keystore: ~/${rel}"
            done < <(find "${HOME}/${dir}" -maxdepth 2 -type f \( -name "*.keystore" -o -name "*.jks" -o -name "*.properties" -o -name "*.p12" -o -name "adbkey*" \) 2>/dev/null || true)
        fi
    done

    if [ ${#EXISTING_ITEMS[@]} -eq 0 ]; then
        echo "Aviso: Nenhum arquivo de segredo encontrado na home para backup." >&2
        exit 1
    fi

    tar -cf "$TMP_TAR" -C "$HOME" "${EXISTING_ITEMS[@]}"

    echo " [+] Cifrando com GPG (AES256)..."
    gpg --batch --yes --symmetric --cipher-algo AES256 --passphrase "$PASSPHRASE" -o "$OUT_FILE" "$TMP_TAR"
    rm -f "$TMP_TAR"

    chmod 600 "$OUT_FILE"
    echo "=== Backup de Segredos criado com sucesso em: ${OUT_FILE} ==="

elif [ "$MODE" = "restore" ]; then
    echo "=== Restaurando Segredos Cifrados ==="
    
    FILE_TO_DECRYPT=""

    if [[ "$TARGET_SOURCE" =~ ^https?:// ]]; then
        echo " [+] Baixando arquivo cifrado de URL HTTPS: ${TARGET_SOURCE}"
        TMP_DOWNLOAD="${TMP_DIR}/downloaded_secrets.gpg"
        curl -fsSL -o "$TMP_DOWNLOAD" "$TARGET_SOURCE"
        FILE_TO_DECRYPT="$TMP_DOWNLOAD"
    else
        FILE_TO_DECRYPT="$TARGET_SOURCE"
    fi

    if [ ! -f "$FILE_TO_DECRYPT" ]; then
        echo "Erro: Arquivo cifrado não encontrado: ${FILE_TO_DECRYPT}" >&2
        exit 1
    fi

    get_passphrase

    TMP_TAR="${TMP_DIR}/restored_archive.tar"
    rm -f "$TMP_TAR"

    echo " [+] Decifrando arquivo com GPG..."
    if ! gpg --batch --yes --decrypt --passphrase "$PASSPHRASE" -o "$TMP_TAR" "$FILE_TO_DECRYPT" 2>/dev/null; then
        echo "Erro: Falha ao decifrar. Senha incorreta ou arquivo corrompido." >&2
        rm -f "$TMP_TAR"
        exit 1
    fi

    echo " [+] Extraindo segredos na home (${HOME})..."
    tar -xf "$TMP_TAR" -C "$HOME"
    rm -f "$TMP_TAR"

    # Ajustar permissões seguras nos arquivos restaurados
    [ -d "${HOME}/.ssh" ] && chmod 700 "${HOME}/.ssh" && chmod 600 "${HOME}/.ssh/"* 2>/dev/null || true
    [ -d "${HOME}/.gnupg" ] && chmod 700 "${HOME}/.gnupg" || true
    [ -f "${HOME}/.env" ] && chmod 600 "${HOME}/.env" || true
    [ -f "${HOME}/.gitconfig" ] && chmod 600 "${HOME}/.gitconfig" || true
    [ -f "${HOME}/.gitcredentials" ] && chmod 600 "${HOME}/.gitcredentials" || true
    [ -f "${HOME}/.notmuch-config" ] && chmod 600 "${HOME}/.notmuch-config" || true
    [ -f "${HOME}/.netrc" ] && chmod 600 "${HOME}/.netrc" || true
    [ -f "${HOME}/.mbsyncrc" ] && chmod 600 "${HOME}/.mbsyncrc" || true
    [ -f "${HOME}/.msmtprc" ] && chmod 600 "${HOME}/.msmtprc" || true
    [ -f "${HOME}/.config/aerc/accounts.conf" ] && chmod 600 "${HOME}/.config/aerc/accounts.conf" || true
    for dir in ".android" ".keystores"; do
        if [ -d "${HOME}/${dir}" ]; then
            chmod 700 "${HOME}/${dir}" 2>/dev/null || true
            find "${HOME}/${dir}" -type f \( -name "*.keystore" -o -name "*.jks" -o -name "*.properties" -o -name "*.p12" -o -name "adbkey" \) -exec chmod 600 {} + 2>/dev/null || true
        fi
    done

    echo "=== Restauração de Segredos concluída com sucesso! ==="
fi
