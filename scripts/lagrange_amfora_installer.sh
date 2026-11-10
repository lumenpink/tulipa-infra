#!/usr/bin/env bash
#
# build_gemini_ports.sh
# Compila e instala Amfora e Lagrange no Debian/Ubuntu a partir do código-fonte,
# seguindo o padrão Unix/BSD ports (instalação em /usr/local).
#

set -euo pipefail

# Definições de diretórios
PREFIX="${PREFIX:-/usr/local}"
WRKDIR="${TMPDIR:-/tmp}/gemini-ports-build"
JOBS="$(nproc 2>/dev/null || echo 2)"

# Cores e formato clássico BSD Ports (===>)
COLOR_PORT="\033[1;32m===>\033[0m"
COLOR_INFO="\033[1;34m ===>\033[0m"
COLOR_WARN="\033[1;33m===> [AVISO]:\033[0m"
COLOR_ERR="\033[1;31m===> [ERRO]:\033[0m"

log_port() { printf "${COLOR_PORT} \033[1m%s\033[0m\n" "$1"; }
log_info() { printf "${COLOR_INFO} %s\n" "$1"; }
log_warn() { printf "${COLOR_WARN} %s\n" "$1"; }
log_err()  { printf "${COLOR_ERR} %s\n" "$1" >&2; exit 1; }

# Ajuste de privilégios para instalação
if [ "$(id -u)" -ne 0 ]; then
    SUDO="sudo"
else
    SUDO=""
fi

# Lista de dependências de compilação
REQUIRED_PKGS=(
    git
    build-essential
    cmake
    pkg-config
    zip
    golang-go
    libsdl2-dev
    libssl-dev
    zlib1g-dev
    libunistring-dev
    libfribidi-dev
    libmpg123-dev
    libwebp-dev
)

# Pacotes condicionais de regex (compatibilidade Bookworm / Trixie / Sid)
OPTIONAL_PKGS=(
    libpcre2-dev
    libpcre3-dev
)

# -------------------------------------------------------------
# Fase 1: Checagem e Instalação de Dependências
# -------------------------------------------------------------
install_dependencies() {
    log_port "Verificando dependências do sistema via apt..."

    $SUDO apt-get update -qq

    local pkgs_to_install=()
    for pkg in "${REQUIRED_PKGS[@]}"; do
        if ! dpkg -s "$pkg" >/dev/null 2>&1; then
            pkgs_to_install+=("$pkg")
        fi
    done

    for pkg in "${OPTIONAL_PKGS[@]}"; do
        if apt-cache show "$pkg" >/dev/null 2>&1 && ! dpkg -s "$pkg" >/dev/null 2>&1; then
            pkgs_to_install+=("$pkg")
        fi
    done

    if [ ${#pkgs_to_install[@]} -gt 0 ]; then
        log_info "Instalando pacotes ausentes: ${pkgs_to_install[*]}"
        $SUDO apt-get install -y --no-install-recommends "${pkgs_to_install[@]}"
    else
        log_info "Todas as ferramentas e bibliotecas já estão presentes."
    fi
}

# -------------------------------------------------------------
# Fase 2: Amfora (Go / Terminal Client)
# -------------------------------------------------------------
build_amfora() {
    log_port "Processando port: net/amfora"
    local amfora_src="${WRKDIR}/amfora"

    log_info "Fetching: clonando repositório git..."
    rm -rf "$amfora_src"
    git clone --depth 1 https://github.com/makeworld-the-better-one/amfora.git "$amfora_src"

    cd "$amfora_src"

    log_info "Building: compilando binário com flags de produção..."
    # Compila via Makefile oficial para injetar versão e tags Git
    if [ -f Makefile ]; then
        make
    else
        go build -ldflags "-s -w" -trimpath
    fi

    log_info "Installing: instalando arquivos em ${PREFIX}..."
    $SUDO install -d "${PREFIX}/bin"
    $SUDO install -m 755 amfora "${PREFIX}/bin/amfora"

    # Instalação opcional do desktop entry e manpages se existirem no repo
    if [ -f amfora.desktop ]; then
        $SUDO install -d "${PREFIX}/share/applications"
        $SUDO install -m 644 amfora.desktop "${PREFIX}/share/applications/amfora.desktop"
    fi

    if [ -d doc/man ]; then
        $SUDO install -d "${PREFIX}/share/man/man1"
        $SUDO install -m 644 doc/man/*.1 "${PREFIX}/share/man/man1/" 2>/dev/null || true
    fi

    log_info "Amfora instalado com sucesso: $("${PREFIX}/bin/amfora" -v 2>/dev/null || echo "ok")"
}

# -------------------------------------------------------------
# Fase 3: Lagrange (C11 + SDL2 / Desktop Client)
# -------------------------------------------------------------
build_lagrange() {
    log_port "Processando port: www/lagrange"
    local lagrange_src="${WRKDIR}/lagrange"

    log_info "Fetching: clonando repositório e submódulos..."
    rm -rf "$lagrange_src"
    git clone --depth 1 https://github.com/skyjake/lagrange.git "$lagrange_src"

    cd "$lagrange_src"
    log_info "Atualizando submódulos (the_Foundation, sealcurses)..."
    git submodule update --init --recursive --depth 1

    log_info "Configuring: gerando build tree com CMake..."
    mkdir -p build && cd build

    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="${PREFIX}" \
        -DENABLE_WEBP=YES \
        -DENABLE_MPG123=YES

    log_info "Building: compilando com ${JOBS} threads..."
    cmake --build . -j"${JOBS}"

    log_info "Installing: efetuando instalação no sistema..."
    $SUDO cmake --install .

    # Atualiza caches do XDG para menus e ícones aparecerem na hora
    if command -v update-desktop-database >/dev/null 2>&1; then
        $SUDO update-desktop-database "${PREFIX}/share/applications" 2>/dev/null || true
    fi
    if command -v gtk-update-icon-cache >/dev/null 2>&1; then
        $SUDO gtk-update-icon-cache -q -t -f "${PREFIX}/share/icons/hicolor" 2>/dev/null || true
    fi

    log_info "Lagrange instalado com sucesso em ${PREFIX}/bin/lagrange"
}

# -------------------------------------------------------------
# Fase 4: Limpeza
# -------------------------------------------------------------
cleanup() {
    log_port "Limpando diretório temporário de compilação (${WRKDIR})..."
    rm -rf "$WRKDIR"
    log_port "Processo finalizado com sucesso."
}

# -------------------------------------------------------------
# Execução Principal
# -------------------------------------------------------------
main() {
    log_port "Iniciando build local de clientes Gemini [Prefix: ${PREFIX}]"
    mkdir -p "$WRKDIR"

    install_dependencies
    build_amfora
    build_lagrange
    cleanup

    printf "\n"
    printf "\033[1;32mInstalação concluída!\033[0m\n"
    printf "  • Amfora (TUI): execute \033[1m%s/bin/amfora\033[0m\n" "$PREFIX"
    printf "  • Lagrange (GUI): execute \033[1m%s/bin/lagrange\033[0m ou abra pelo lançador do sistema\n" "$PREFIX"
}

main "$@"