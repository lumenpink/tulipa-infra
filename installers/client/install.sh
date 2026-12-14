#!/usr/bin/env bash
set -e

# Parsing de Parâmetros CLI
FORCE_REBUILD=false
RESTORE_SOURCE=""
PASSPHRASE=""
DO_BACKUP=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        -f|--force-rebuild|--rebuild)
            FORCE_REBUILD=true
            shift
            ;;
        -r|--restore)
            if [[ $# -gt 1 && ! "$2" =~ ^- ]]; then
                RESTORE_SOURCE="$2"
                shift 2
            else
                echo "Erro: -r/--restore requer um caminho de arquivo ou URL HTTPS" >&2
                exit 1
            fi
            ;;
        -p|--passphrase)
            if [[ $# -gt 1 && ! "$2" =~ ^- ]]; then
                PASSPHRASE="$2"
                shift 2
            else
                echo "Erro: -p/--passphrase requer uma senha" >&2
                exit 1
            fi
            ;;
        -b|--backup)
            DO_BACKUP=true
            shift
            ;;
        *)
            shift
            ;;
    esac
done

# Cores para output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}=== Iniciando Instalação Unificada (PC & Tablet) ===${NC}"
if [ "$FORCE_REBUILD" = true ]; then
    echo -e "${BLUE}-> Modo de Recompilação Forçada (--force-rebuild) Ativado!${NC}"
fi

# 1. Detecção Automática de Ambiente
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
if [ -f "$SCRIPT_DIR/env_detect.sh" ]; then
    source "$SCRIPT_DIR/env_detect.sh"
elif [ -f ~/.config/i3/scripts/env_detect.sh ]; then
    source ~/.config/i3/scripts/env_detect.sh
fi

if [ "$IS_TERMUX" = true ]; then
    echo -e "${GREEN}-> Ambiente Detectado: TABLET (Termux - Android)${NC}"
else
    echo -e "${GREEN}-> Ambiente Detectado: PC (Debian Linux)${NC}"
fi

# 2. Instalar Pacotes Necessários de forma Dinâmica
echo -e "${BLUE}-> Verificando e instalando pacotes de sistema...${NC}"
if [ "$IS_TERMUX" = true ]; then
    # Garantir repositórios extras do Termux (x11-repo, tur-repo, root-repo, glibc-repo) e atualizar pacotes
    echo "   Garantindo repositórios de pacotes extras, atualizando índices e realizando upgrade no Termux..."
    pkg install -y x11-repo tur-repo root-repo glibc-repo 2>/dev/null || pkg install -y x11-repo || true
    pkg update -y
    pkg upgrade -y

    # Lista de pacotes do Termux (Android)
    # Nota: ncurses-term é essencial para prover os arquivos terminfo do st-256color e st, permitindo que o byobu reconheça o terminal st.
    REQUIRED_PACKAGES=(
        i3 rofi feh ttf-nerd-fonts-symbols dunst libnotify xorg-xrdb
        fontconfig-utils git make clang pkg-config libx11 libxft
        libxrender harfbuzz netsurf isync msmtp curl python3 gnupg
        neovim yazi aerc lazygit notmuch openssh dbus cronie glib
        xorg-xsetroot xorg-xhost python-pip termux-tools termux-api
        autoconf automake dnsutils inetutils patchelf glibc-runner glib-glibc
        byobu termux-x11-nightly file proot-distro xorg-fonts-misc xorg-fonts-alias xorg-fonts-75dpi xorg-fonts-100dpi mosh
    )
    
    MISSING_PACKAGES=()
    for pkg in "${REQUIRED_PACKAGES[@]}"; do
        if ! dpkg -l | grep -qw "$pkg" 2>/dev/null; then
            MISSING_PACKAGES+=("$pkg")
        fi
    done
    
    if [ ${#MISSING_PACKAGES[@]} -gt 0 ]; then
        echo "   Instalando pacotes ausentes via Termux pkg: ${MISSING_PACKAGES[*]}"
        for pkg in "${MISSING_PACKAGES[@]}"; do
            pkg install -y "$pkg" || echo "   [Aviso] O pacote '$pkg' não pôde ser instalado via pkg direto, tentando alternativa..."
        done
    else
        echo "   Todos os pacotes necessários já estão instalados no Termux."
    fi
else
    # Lista de pacotes do Debian (PC) - Incluindo toda a pilha gráfica do X11,
    # gerenciador de rede NetworkManager e Thunar a partir de um Debian Server puro!
    # Nota: ncurses-term é essencial para prover os arquivos terminfo do st-256color e st, permitindo que o byobu reconheça o terminal st.
    echo "   Atualizando repositórios e realizando upgrade de pacotes no Debian (apt update && apt upgrade)..."
    sudo apt update
    sudo apt upgrade -y

    REQUIRED_PACKAGES=(
        xorg xserver-xorg xinit dbus-x11 i3 rofi i3blocks fonts-firacode
        picom flameshot nsxiv brightnessctl dunst libnotify-bin aerc
        netsurf-gtk isync alsa-utils network-manager network-manager-applet
        nm-connection-editor thunar xarchiver git wget curl python3
        x11-xserver-utils msmtp msmtp-mta dovecot-imapd libx11-dev libxft-dev libxext-dev
        libfontconfig1-dev libxrender-dev libharfbuzz-dev pkg-config make gcc
        neovim yazi lazygit redshift kitty python3-pip bind9-dnsutils telnet notmuch
        byobu ncurses-term mosh tar xz-utils
    )
    
    MISSING_PACKAGES=()
    for pkg in "${REQUIRED_PACKAGES[@]}"; do
        if ! dpkg -l | grep -qw "$pkg" 2>/dev/null; then
            MISSING_PACKAGES+=("$pkg")
        fi
    done
    
    if [ ${#MISSING_PACKAGES[@]} -gt 0 ]; then
        echo "   Instalando pacotes ausentes via Debian apt: ${MISSING_PACKAGES[*]}"
        sudo apt install -y "${MISSING_PACKAGES[@]}"
    else
        echo "   Todos os pacotes do Debian já estão instalados."
    fi
fi

# 3. Configurações de Hardware e Energia (Apenas PC)
if [ "$IS_TERMUX" = false ]; then
    echo -e "${BLUE}-> Configurando GPU e suspensão no PC...${NC}"
    # Isolamento de GPU (Intel)
    sudo mkdir -p /etc/X11/xorg.conf.d
    if [ ! -f /etc/X11/xorg.conf.d/10-intel.conf ]; then
        sudo tee /etc/X11/xorg.conf.d/10-intel.conf > /dev/null << 'EOF'
Section "Device"
    Identifier  "Intel Graphics"
    Driver      "modesetting"
    BusID       "PCI:0:2:0"
EndSection
EOF
    fi
    
    # Desativar Panel Self Refresh (PSR) e Display C-states na GPU Intel i915
    # (Evita congelamento/desligamento do painel eDP após idle em chips Kaby Lake HD 630)
    sudo mkdir -p /etc/modprobe.d
    if [ ! -f /etc/modprobe.d/i915.conf ]; then
        sudo tee /etc/modprobe.d/i915.conf > /dev/null << 'EOF'
options i915 enable_psr=0 enable_dc=0
EOF
    fi
    
    # systemd-logind (ignorar tampa)
    sudo mkdir -p /etc/systemd/logind.conf.d/
    if [ ! -f /etc/systemd/logind.conf.d/99-dont-suspend.conf ]; then
        sudo tee /etc/systemd/logind.conf.d/99-dont-suspend.conf > /dev/null << 'EOF'
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
LidSwitchIgnoreInhibited=no
EOF
        sudo systemctl restart systemd-logind || true
    fi
    
    # Mascarar alvos de suspensão do laptop
    if [ "$(systemctl is-enabled suspend.target 2>/dev/null || true)" != "masked" ]; then
        sudo systemctl mask suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target || true
    fi
    
    # Ativar e iniciar o NetworkManager para garantir conectividade
    sudo systemctl enable --now NetworkManager || true
fi

# 4. Criar Diretórios de Configuração do Usuário
echo -e "${BLUE}-> Criando diretórios de configuração...${NC}"
mkdir -p ~/.config/i3/scripts
mkdir -p ~/.config/kitty
mkdir -p ~/.config/i3blocks
mkdir -p ~/.config/yazi
mkdir -p ~/.config/aerc
mkdir -p ~/.config/nvim
mkdir -p ~/.config/fontconfig
mkdir -p ~/.config/lazygit
mkdir -p ~/.msmtp.queue

# 5. Copiar Configurações de Backup Comuns e Específicas
echo -e "${BLUE}-> Copiando arquivos de configuração...${NC}"
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"

# Copia i3 config comum (o i3_config do backup já inclui include local_config)
cp "$SCRIPT_DIR/debian/configs/i3_config" ~/.config/i3/config

# Copia i3blocks dinâmico de acordo com o dispositivo
if [ "$IS_TERMUX" = true ]; then
    cp "$SCRIPT_DIR/termux/configs/i3blocks_tablet.conf" ~/.config/i3blocks/config
else
    cp "$SCRIPT_DIR/debian/configs/i3blocks.conf" ~/.config/i3blocks/config
    cp "$SCRIPT_DIR/debian/configs/kitty.conf" ~/.config/kitty/kitty.conf
fi

cp "$SCRIPT_DIR/common/configs/yazi.toml" ~/.config/yazi/yazi.toml
if [ "$IS_TERMUX" = true ]; then
    cp "$SCRIPT_DIR/termux/configs/Xresources_tablet" ~/.Xresources
else
    cp "$SCRIPT_DIR/debian/configs/Xresources" ~/.Xresources
fi
cp "$SCRIPT_DIR/common/configs/aerc_binds.conf" ~/.config/aerc/binds.conf
cp "$SCRIPT_DIR/common/configs/aerc_accounts.conf" ~/.config/aerc/accounts.conf
cp "$SCRIPT_DIR/debian/configs/fontconfig_fonts.conf" ~/.config/fontconfig/fonts.conf
cp "$SCRIPT_DIR/common/configs/lazygit_config.yml" ~/.config/lazygit/config.yml
cp "$SCRIPT_DIR/common/configs/dircolors" ~/.dircolors
mkdir -p ~/.config/nvim
cp "$SCRIPT_DIR/common/configs/nvim/init.lua" ~/.config/nvim/init.lua

# Configurar alias vim="nvim" no ~/.bashrc para evitar modo compatibilidade
if ! grep -q 'alias vim=' ~/.bashrc 2>/dev/null; then
    echo 'alias vim="nvim"' >> ~/.bashrc
fi

# Configurar variável BAQUARA_LOCAL para o plugin minuet-ai do Neovim
if ! grep -q 'BAQUARA_LOCAL=' ~/.bashrc 2>/dev/null; then
    echo 'export BAQUARA_LOCAL="local"' >> ~/.bashrc
fi

# Configura teclas extras do Termux (barra acima do teclado)
if [ "$IS_TERMUX" = true ]; then
    mkdir -p ~/.termux
    if ! grep -q "^extra-keys" ~/.termux/termux.properties 2>/dev/null; then
        echo "extra-keys = [['F1','F2','F3','F4','F5','F6','F7','F8','F9','F10','F11','F12','HOME','PGUP','PGDN','END','DRAWER']]" \
            >> ~/.termux/termux.properties
    fi
    termux-reload-settings 2>/dev/null || true
fi

# Configurar suporte a cores customizadas do ls (~/.dircolors) no ~/.bashrc
if ! grep -q "\.dircolors" ~/.bashrc 2>/dev/null; then
    cat << 'EOF' >> ~/.bashrc

# Carregar esquema de cores customizado do ls (~/.dircolors)
if command -v dircolors >/dev/null 2>&1; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)"
fi
EOF
fi

# Gerar arquivo ~/.notmuch-config se não existir
if [ -f "$SCRIPT_DIR/common/configs/notmuch_config" ]; then
    sed "s#HOME_DIR#$HOME#g" "$SCRIPT_DIR/common/configs/notmuch_config" > ~/.notmuch-config
fi

# Criar arquivo ~/.env a partir do template se não existir
if [ ! -f ~/.env ] && [ -f "$SCRIPT_DIR/common/configs/env_template" ]; then
    cp "$SCRIPT_DIR/common/configs/env_template" ~/.env
    chmod 600 ~/.env
fi

# Carregar recursos do X11 se houver display ativo e recarregar cache de fontes
if [ -n "$DISPLAY" ]; then
    xrdb -merge ~/.Xresources 2>/dev/null || true
fi
fc-cache -f 2>/dev/null || true

# Copiar scripts e dar permissão de execução
cp "$SCRIPT_DIR/common/scripts/"* ~/.config/i3/scripts/
if [ "$IS_TERMUX" = true ]; then
    cp "$SCRIPT_DIR/termux/scripts/"* ~/.config/i3/scripts/
else
    cp "$SCRIPT_DIR/debian/scripts/"* ~/.config/i3/scripts/
fi
chmod +x ~/.config/i3/scripts/*

# Criar atalhos (symlinks) na pasta bin local para acesso global
mkdir -p ~/.local/bin
ln -sf ~/.config/i3/scripts/gengit ~/.local/bin/gengit
ln -sf ~/.config/i3/scripts/update-antigravity ~/.local/bin/update-antigravity
ln -sf ~/.config/i3/scripts/update-antigravity ~/.local/bin/agy
ln -sf ~/.config/i3/scripts/termux_start_x11.sh ~/.local/bin/start-i3
ln -sf ~/.config/i3/scripts/termux_start_x11.sh ~/.local/bin/termux_start_x11
ln -sf ~/.config/i3/scripts/termux_start_nomachine.sh ~/.local/bin/start-nomachine
ln -sf ~/.config/i3/scripts/termux_start_nomachine.sh ~/.local/bin/start-nx
ln -sf ~/.config/i3/scripts/secrets_vault.sh ~/.local/bin/secrets-vault
ln -sf ~/.config/i3/scripts/secrets_vault.sh ~/.local/bin/vault
ln -sf ~/.config/i3/scripts/vim ~/.local/bin/vim
ln -sf ~/.config/i3/scripts/fix_display.sh ~/.local/bin/fix-display
ln -sf ~/.config/i3/scripts/baquara-sync.sh ~/.local/bin/baquara-sync

if [ "$IS_TERMUX" = true ]; then
    PREFIX_PATH="${PREFIX:-/data/data/com.termux/files/usr}"
    mkdir -p "${PREFIX_PATH}/bin"
    ln -sf ~/.config/i3/scripts/termux_start_x11.sh "${PREFIX_PATH}/bin/start-i3"
    ln -sf ~/.config/i3/scripts/termux_start_x11.sh "${PREFIX_PATH}/bin/termux_start_x11"
    ln -sf ~/.config/i3/scripts/termux_start_nomachine.sh "${PREFIX_PATH}/bin/start-nomachine"
    ln -sf ~/.config/i3/scripts/termux_start_nomachine.sh "${PREFIX_PATH}/bin/start-nx"
    ln -sf ~/.config/i3/scripts/gengit "${PREFIX_PATH}/bin/gengit"
    ln -sf ~/.config/i3/scripts/update-antigravity "${PREFIX_PATH}/bin/update-antigravity"
    ln -sf ~/.config/i3/scripts/update-antigravity "${PREFIX_PATH}/bin/agy"
    ln -sf ~/.config/i3/scripts/secrets_vault.sh "${PREFIX_PATH}/bin/secrets-vault"
    ln -sf ~/.config/i3/scripts/secrets_vault.sh "${PREFIX_PATH}/bin/vault"
fi

# Associar formatos de imagem padrão com o nsxiv (apenas no PC)
if [ "$IS_TERMUX" = false ]; then
    echo -e "${BLUE}-> Associando formatos de imagem (jpg, png, gif, bmp, webp, tiff) ao nsxiv...${NC}"
    xdg-mime default nsxiv.desktop image/jpeg image/png image/gif image/bmp image/webp image/tiff || true
fi

# 6. Gerar config.local dinamicamente
echo -e "${BLUE}-> Gerando arquivo config.local específico do hardware...${NC}"
LOCAL_CONFIG=~/.config/i3/config.local
rm -f "$LOCAL_CONFIG"

if [ "$IS_TERMUX" = true ]; then
    # Configuração local do Tablet (Minimalismo total com xsetroot)
    cat << 'EOF' > "$LOCAL_CONFIG"
# --- Configurações Locais do Tablet (Termux) ---
# Definir cor de fundo sólida minimalista X11 (sem feh)
exec --no-startup-id xsetroot -solid "#1e1e2e"
EOF
else
    # Configuração local do PC (Laptop)
    cat << 'EOF' > "$LOCAL_CONFIG"
# --- Configurações Locais do PC (Laptop) ---
# Definir cor de fundo sólida X11 para evitar tela preta unrendered
exec_always --no-startup-id xsetroot -solid "#1e1e2e"

# Desativar protetor de tela (Screen Saver) e desligamento de tela automático (DPMS)
exec_always --no-startup-id xset s off
exec_always --no-startup-id xset s noblank
exec_always --no-startup-id xset -dpms

# Compositor de janelas Picom (usando backend xrender resiliente e exec_always)
exec_always --no-startup-id pkill -f picom 2>/dev/null || true
exec_always --no-startup-id picom --backend xrender --vsync -b

# Filtro Redshift no Boot (Cor quente 3700K)
exec --no-startup-id redshift -O 3700K -g 1.2
EOF
fi
echo "   Arquivo $LOCAL_CONFIG gerado com sucesso."

# 7. Configuração de Autologin no TTY1 (Apenas PC / Debian Server)
if [ "$IS_TERMUX" = false ]; then
    echo -e "${BLUE}-> Configurando autologin de ponta a ponta no TTY1...${NC}"
    TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || echo $USER)}"
    sudo mkdir -p /etc/systemd/system/getty@tty1.service.d
    sudo tee /etc/systemd/system/getty@tty1.service.d/autologin.conf > /dev/null << EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin ${TARGET_USER} --noclear %I \$TERM
EOF
    
    # Desativar display managers (LightDM/GDM) se instalados
    sudo systemctl disable lightdm || true
    sudo systemctl disable gdm3 || true
    
    # Adicionar disparo automático do startx no ~/.profile
    if ! grep -q "exec startx" ~/.profile 2>/dev/null; then
        cat << 'EOF' >> ~/.profile

# Iniciar o servidor gráfico X11 automaticamente apenas ao logar no TTY1
if [ -z "$DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    exec startx
fi
EOF
    fi
    
    # Deploy do ~/.xinitrc
    cp "$SCRIPT_DIR/debian/configs/xinitrc" ~/.xinitrc
    chmod +x ~/.xinitrc

    # Recarregar o systemd e aplicar a nova configuração do getty imediatamente
    echo "   Recarregando systemd e reiniciando getty@tty1.service..."
    sudo systemctl daemon-reload || true
    sudo systemctl reset-failed getty@tty1.service || true
    sudo systemctl restart getty@tty1.service || true
fi


# 8. Compilar e Instalar o i3blocks (no Termux) e st-flexipatch
if [ "$IS_TERMUX" = true ]; then
    echo -e "${BLUE}-> Configurando i3blocks...${NC}"
    if [ "$FORCE_REBUILD" = true ] || ! command -v i3blocks &> /dev/null; then
        echo "   Clonando e compilando i3blocks nativamente..."
        rm -rf ~/i3blocks
        git clone --depth 1 https://github.com/vivien/i3blocks ~/i3blocks
        cd ~/i3blocks
        ./autogen.sh 2>/dev/null || true
        ./configure --prefix="${PREFIX:-/data/data/com.termux/files/usr}" 2>/dev/null || true
        make CC=clang PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
        make install PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
        cd "$SCRIPT_DIR"
        echo "   i3blocks compilado e instalado com sucesso."
    else
        echo "   O i3blocks já está instalado."
    fi
fi

echo -e "${BLUE}-> Configurando terminal st-flexipatch...${NC}"
if [ "$FORCE_REBUILD" = true ] || ( [ ! -f /usr/local/bin/st ] && [ ! -f "${PREFIX:-/data/data/com.termux/files/usr}/bin/st" ] ); then
    echo "   Clonando e compilando st-flexipatch..."
    rm -rf ~/st-flexipatch
    git clone --depth 1 https://github.com/bakkeby/st-flexipatch.git ~/st-flexipatch
    
    if [ -d "$SCRIPT_DIR/debian/st-flexipatch" ]; then
        cp "$SCRIPT_DIR/debian/st-flexipatch/patches.h" ~/st-flexipatch/patches.h
        cp "$SCRIPT_DIR/debian/st-flexipatch/config.h" ~/st-flexipatch/config.h
        cp "$SCRIPT_DIR/debian/st-flexipatch/config.mk" ~/st-flexipatch/config.mk
    fi
    
    cd ~/st-flexipatch
    if [ "$IS_TERMUX" = true ]; then
        # Compilação nativa no Termux (usando clang, PREFIX do Termux e sem sudo)
        TERMUX_PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
        make CC=clang PREFIX="$TERMUX_PREFIX"
        make install PREFIX="$TERMUX_PREFIX"
    else
        # Compilação no Debian (usando gcc e sudo)
        make CC=gcc
        sudo make install
    fi
    cd "$SCRIPT_DIR"
    echo "   st-flexipatch compilado e instalado com sucesso."
else
    echo "   O terminal st já está instalado."
fi

# 8.1. Instalação e Atualização do Betterbird pt-BR via Tarball Oficial (Apenas PC)
if [ "$IS_TERMUX" = false ]; then
    echo -e "${BLUE}-> Configurando Betterbird (pt-BR)...${NC}"
    if [ "$FORCE_REBUILD" = true ] || [ ! -x /opt/betterbird/betterbird ]; then
        echo "   Consultando versão pt-BR mais recente do Betterbird..."
        BETTERBIRD_URL=$(curl -s "https://www.betterbird.eu/downloads/getloc.php?os=linux&lang=pt-BR&version=release" | tr -d '\r\n')
        
        if [ -n "$BETTERBIRD_URL" ]; then
            echo "   Baixando Betterbird pt-BR ($BETTERBIRD_URL)..."
            TMP_DIR=$(mktemp -d)
            ARCHIVE_NAME=$(basename "$BETTERBIRD_URL")
            
            curl -sSL "$BETTERBIRD_URL" -o "$TMP_DIR/$ARCHIVE_NAME"
            
            echo "   Extraindo para /opt/betterbird..."
            sudo rm -rf /opt/betterbird
            sudo mkdir -p /opt/betterbird
            sudo tar -xf "$TMP_DIR/$ARCHIVE_NAME" -C /opt/betterbird --strip-components=1
            rm -rf "$TMP_DIR"
            
            echo "   Criando atalho global /usr/local/bin/betterbird..."
            sudo ln -sf /opt/betterbird/betterbird /usr/local/bin/betterbird
            
            echo "   Criando entrada de aplicativo de desktop (.desktop)..."
            sudo mkdir -p /usr/share/applications
            sudo tee /usr/share/applications/eu.betterbird.Betterbird.desktop > /dev/null << 'EOF'
[Desktop Entry]
Encoding=UTF-8
Name=Betterbird
Comment=Cliente de E-mail Betterbird (pt-BR)
Exec=/opt/betterbird/betterbird %u
Icon=/opt/betterbird/chrome/icons/default/default128.png
Terminal=false
Type=Application
Categories=Network;Email;News;GTK;
StartupWMClass=eu.betterbird.Betterbird
MimeType=message/rfc822;x-scheme-handler/mailto;
EOF
            echo "   Betterbird pt-BR instalado e configurado com sucesso."
        else
            echo "   [Aviso] Não foi possível obter o link de download do Betterbird pt-BR."
        fi
    else
        echo "   O Betterbird já está instalado em /opt/betterbird."
    fi
fi

# 9. Configuração do Servidor de E-mail Local (Dovecot, mbsync, msmtpd)
if [ "$IS_TERMUX" = false ]; then
    echo -e "${BLUE}-> Configurando Dovecot, mbsync e msmtp...${NC}"
    
    # 9.1. Copiar configurações de e-mail do usuário
    cp "$SCRIPT_DIR/common/configs/mbsyncrc" ~/.mbsyncrc
    cp "$SCRIPT_DIR/common/configs/msmtprc_template" ~/.msmtprc
    chmod 600 ~/.msmtprc
    
    # 9.2. Configurar o Dovecot v2.4
    sudo mkdir -p /etc/dovecot
    sudo cp "$SCRIPT_DIR/debian/configs/dovecot.conf" /etc/dovecot/dovecot.conf
    sudo systemctl enable --now dovecot || true
    
    # 9.3. Configurar msmtpd (SMTP local na porta 25)
    sudo cp "$SCRIPT_DIR/common/configs/msmtprc_template" /etc/msmtprc
    sudo chown root:msmtp /etc/msmtprc
    sudo chmod 640 /etc/msmtprc
    
    TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || echo $USER)}"
    sed "s/%USER%/$TARGET_USER/g" "$SCRIPT_DIR/debian/configs/msmtpd.service" | sudo tee /etc/systemd/system/msmtpd.service > /dev/null
    sudo systemctl daemon-reload
    sudo systemctl enable --now msmtpd || true
    
    echo "   Configurações de e-mail local aplicadas e serviços iniciados."
else
    # Configurar inicialização automática dos serviços no Termux (~/.bashrc)
    echo -e "${BLUE}-> Configurando disparo automático dos serviços no Termux (~/.bashrc)...${NC}"
    mkdir -p ~/.config/i3/scripts
    if ! grep -q "termux_start_services.sh" ~/.bashrc 2>/dev/null; then
        cat << 'EOF' >> ~/.bashrc

# Disparar serviços locais do Termux (sshd, crond, msmtpd) em segundo plano
~/.config/i3/scripts/termux_start_services.sh >/dev/null 2>&1
EOF
    fi
    # Disparar imediatamente para esta sessão
    ~/.config/i3/scripts/termux_start_services.sh >/dev/null 2>&1 || true
fi

# 9.4. Configuração do agendamento de e-mail via Crontab (Debian e Termux)
echo -e "${BLUE}-> Configurando agendamento da sincronização de e-mails na crontab...${NC}"
MAIL_SYNC_INTERVAL="*/5 * * * *"
MAIL_CRON_JOB="$MAIL_SYNC_INTERVAL ~/.config/i3/scripts/sync_mail.sh --silent >/dev/null 2>&1"
EXISTING_CRON=$(crontab -l 2>/dev/null | grep -v "sync_mail\.sh" || true)
(echo "$EXISTING_CRON"; echo "$MAIL_CRON_JOB") | sed '/^$/d' | crontab -
echo "   Agendamento do sync_mail.sh atualizado na crontab ($MAIL_SYNC_INTERVAL)."

if ! crontab -l 2>/dev/null | grep -q 'zotero-keepalive'; then
    EXISTING_CRON=$(crontab -l 2>/dev/null || true)
    (echo "$EXISTING_CRON"; echo "*/5 * * * * ~/.config/i3/scripts/zotero-keepalive.sh # zotero-keepalive (tulipa-infra)") | sed '/^$/d' | crontab -
    echo "   Agendamento do zotero-keepalive.sh adicionado na crontab (*/5 * * * *)."
fi

# 9.5. Configuração do agendamento do Baquara RAG (Código + Obsidian)
if [ "$IS_TERMUX" = false ]; then
    echo -e "${BLUE}-> Configurando timer do Baquara RAG no systemd user...${NC}"
    mkdir -p ~/.config/systemd/user
    if [ -d "$SCRIPT_DIR/debian/configs/systemd" ]; then
        cp "$SCRIPT_DIR/debian/configs/systemd/baquara-sync."* ~/.config/systemd/user/
        systemctl --user daemon-reload || true
        systemctl --user enable --now baquara-sync.timer || true
        echo "   Timer do Baquara RAG ativado com sucesso (a cada 30 minutos)."
    fi
fi

# 10. Instalação e Atualização do Antigravity (agy)
echo -e "${BLUE}-> Instalando e atualizando a CLI e plataforma Antigravity (agy)...${NC}"
FORCE_FLAG=""
if [ "$FORCE_REBUILD" = true ]; then
    FORCE_FLAG="--force"
fi

if [ "$IS_TERMUX" = true ]; then
    "$SCRIPT_DIR/common/scripts/update-antigravity" $FORCE_FLAG || true
else
    sudo "$SCRIPT_DIR/common/scripts/update-antigravity" $FORCE_FLAG || true
fi

# 11. Instalação e Patch do NoMachine ARM64 (Apenas no Termux)
if [ "$IS_TERMUX" = true ]; then
    echo -e "${BLUE}-> Baixando e aplicando patch no NoMachine ARM64 para Termux...${NC}"
    "$SCRIPT_DIR/termux/scripts/install_nomachine_termux.sh" $FORCE_FLAG || true
fi

# 12. Backup ou Restauração de Segredos se Solicitado
if [ -n "$RESTORE_SOURCE" ]; then
    echo -e "${BLUE}-> Restaurando segredos cifrados de ${RESTORE_SOURCE}...${NC}"
    PASS_ARG=()
    [ -n "$PASSPHRASE" ] && PASS_ARG=("-p" "$PASSPHRASE")
    "$SCRIPT_DIR/common/scripts/secrets_vault.sh" -r "$RESTORE_SOURCE" "${PASS_ARG[@]}" || true
elif [ "$DO_BACKUP" = true ]; then
    echo -e "${BLUE}-> Criando backup cifrado de segredos em ~/secrets_backup.gpg...${NC}"
    PASS_ARG=()
    [ -n "$PASSPHRASE" ] && PASS_ARG=("-p" "$PASSPHRASE")
    "$SCRIPT_DIR/common/scripts/secrets_vault.sh" -b "${PASS_ARG[@]}" || true
fi

echo -e "${GREEN}=== Instalação Concluída com Sucesso! ===${NC}"
if [ "$IS_TERMUX" = false ]; then
    echo "Reinicie a sua máquina para testar o autologin direto no i3wm!"
else
    echo "Por favor, recarregue as configurações do i3wm usando: Mod + Shift + R"
fi
