#!/bin/bash
# Baquara Installer V24 (Hardened & Homelab-in-a-Box Edition)

set -e

# --- Configurações ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="Baquara"
BASE_DIR="/data"
CREDENTIALS_FILE="/root/baquara_credentials.txt"
SECRETS_FILE="$BASE_DIR/.system_secrets"
CONFIG_FILE="/root/.baquara.conf"
SILENT_MODE=false
WIPE_MODE=false

# Headscale (DER)
HEADSCALE_DERP_DIR="$SCRIPT_DIR/stacks/vpn/data"
HEADSCALE_DERP_FILE="$HEADSCALE_DERP_DIR/derp_map.json"
HEADSCALE_DERP_URL="https://controlplane.tailscale.com/derpmap/default"

# Cores
GREEN='\033[1;32m'
BLUE='\033[1;34m'
CYAN='\033[1;36m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
NC='\033[0m'

# Logs
log() { echo -e "${BLUE}[$APP_NAME]${NC} $1"; }
warn() { echo -e "${YELLOW}[AVISO]${NC} $1"; }
success() { echo -e "${GREEN}[SUCESSO]${NC} $1"; }
error() { echo -e "${RED}[ERRO]${NC} $1"; exit 1; }

# Personalização de Cores e Contraste do Whiptail (Hacker Dark Mode)
export NEWT_COLORS='
root=,black
window=lightgray,black
border=green,black
shadow=,black
title=green,black
textbox=lightgray,black
button=black,green
actbutton=white,green
compactbutton=black,green
checkbox=lightgray,black
actcheckbox=white,green
entry=black,lightgray
disentry=gray,black
label=lightgray,black
listbox=lightgray,black
actlistbox=white,green
'

if [ "$EUID" -ne 0 ]; then error "Execute como root (sudo)."; fi

HUMAN_USER=$(id -nu 1000 2>/dev/null || echo "admin")
HUMAN_HOME=$(eval echo "~$HUMAN_USER")

# --- WIPE MODE ---
while [[ "$#" -gt 0 ]]; do
    case $1 in
        --name) APP_NAME="$2"; shift ;;
        --silent) SILENT_MODE=true ;;
        --wipe) WIPE_MODE=true ;; 
        *) echo "Parametro desconhecido: $1"; exit 1 ;;
    esac
    shift
done

if [ "$WIPE_MODE" = true ]; then
    clear
    echo -e "${RED}!!! WIPE MODE (Preservando .baquara.conf) !!!${NC}"
    echo -n "Digite 'SIM' para apagar os dados das Stacks, Volumes e Segredos: "
    read CONFIRM
    if [ "$CONFIRM" != "SIM" ]; then error "Cancelado."; fi
    
    log "Destruindo containers e volumes..."
    if [ -n "$(docker ps -aq)" ]; then docker stop $(docker ps -aq) 2>/dev/null || true; docker rm $(docker ps -aq) 2>/dev/null || true; fi
    docker network prune -f >/dev/null 2>&1 || true
    docker volume prune -f >/dev/null 2>&1 || true
    
    log "Apagando diretórios de dados (data) e caches (cache)..."
    rm -rf "$SCRIPT_DIR"/stacks/*/data "$SCRIPT_DIR"/stacks/*/cache
    rm -f "$CREDENTIALS_FILE" "$SECRETS_FILE"
    
    success "Limpeza concluída! O arquivo de configuração em $CONFIG_FILE foi preservado."
    exit 0
fi

# --- 0. PREPARAÇÃO DE REPOSITÓRIOS ---
rm -f /etc/apt/sources.list.d/{docker.list,vscode.list,nvidia-container-toolkit.list,zotero.list} 2>/dev/null || true

if ! grep -q "non-free-firmware" /etc/apt/sources.list 2>/dev/null; then
    log "Configurando repositórios Debian Trixie..."
    cat <<EOF > /etc/apt/sources.list
deb https://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb https://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb https://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
EOF
    apt-get update -qq
fi

log "Instalando dependências base..."
DEBIAN_FRONTEND=noninteractive apt-get install -y \
    curl wget gnupg ca-certificates lsb-release iputils-ping ethtool \
    net-tools apt-transport-https git jq micro htop rsync whiptail openssh-client \
    linux-headers-amd64 build-essential firmware-linux python3 python3-bcrypt >/dev/null

# --- 1. CONFIGURAÇÃO ---
if [ -f "$CONFIG_FILE" ]; then source "$CONFIG_FILE"; fi

sanitize_input() {
    echo "$1" | sed -e 's/[^a-zA-Z0-9@._-]//g'
}

save_config() {
    mkdir -p "$BASE_DIR"
    echo "APP_NAME=\"$APP_NAME\"" > "$CONFIG_FILE"
    echo "DOMAIN=\"$DOMAIN\"" >> "$CONFIG_FILE"
    echo "EMAIL_ADMIN=\"$EMAIL_ADMIN\"" >> "$CONFIG_FILE"
    echo "EMAIL_GIT=\"$EMAIL_GIT\"" >> "$CONFIG_FILE"
    echo "GIT_NAME=\"$GIT_NAME\"" >> "$CONFIG_FILE"
    echo "CF_TOKEN=\"$CF_TOKEN\"" >> "$CONFIG_FILE"
    echo "CHOICES=\"$CHOICES\"" >> "$CONFIG_FILE"
    echo "USER1_NAME=\"$USER1_NAME\"" >> "$CONFIG_FILE"
    echo "USER1_EMAIL=\"$USER1_EMAIL\"" >> "$CONFIG_FILE"
    echo "USER1_PASS=\"$USER1_PASS\"" >> "$CONFIG_FILE"
    echo "USER2_NAME=\"$USER2_NAME\"" >> "$CONFIG_FILE"
    echo "USER2_EMAIL=\"$USER2_EMAIL\"" >> "$CONFIG_FILE"
    echo "USER2_PASS=\"$USER2_PASS\"" >> "$CONFIG_FILE"
    chmod 600 "$CONFIG_FILE"
}

if [ "$SILENT_MODE" = false ]; then
    if [ -z "$APP_NAME" ]; then
        NEW_NAME=$(whiptail --inputbox "Host Name:" 10 60 "Baquara" 3>&1 1>&2 2>&3 || echo "Baquara")
        APP_NAME=$(sanitize_input "$NEW_NAME")
    fi
    [ -z "$GIT_NAME" ] && GIT_NAME=$(whiptail --inputbox "Git Name:" 10 60 "Admin User" 3>&1 1>&2 2>&3 || echo "Admin User")
    [ -z "$EMAIL_GIT" ] && EMAIL_GIT=$(whiptail --inputbox "Git Email:" 10 60 "git@example.com" 3>&1 1>&2 2>&3 || echo "git@example.com")
    [ -z "$EMAIL_ADMIN" ] && EMAIL_ADMIN=$(whiptail --inputbox "Admin Email:" 10 60 "$EMAIL_GIT" 3>&1 1>&2 2>&3 || echo "$EMAIL_GIT")
    [ -z "$DOMAIN" ] && DOMAIN=$(whiptail --inputbox "Domínio:" 10 60 "lohn.in" 3>&1 1>&2 2>&3 || echo "lohn.in")
    DOMAIN=$(sanitize_input "$DOMAIN")

    # Perguntas para bootstrapping do LLDAP
    if [ -z "$USER1_NAME" ]; then
        USER1_NAME=$(whiptail --inputbox "Nome do Usuario 1 (SSO Admin):" 10 60 "lumen" 3>&1 1>&2 2>&3 || echo "lumen")
        USER1_EMAIL=$(whiptail --inputbox "Email do Usuario 1:" 10 60 "lumen@$DOMAIN" 3>&1 1>&2 2>&3 || echo "lumen@$DOMAIN")
        USER1_PASS=$(whiptail --passwordbox "Senha do Usuario 1:" 10 60 3>&1 1>&2 2>&3 || echo "")
        [ -z "$USER1_PASS" ] && USER1_PASS=$(openssl rand -hex 8)
    fi
    if [ -z "$USER2_NAME" ]; then
        USER2_NAME=$(whiptail --inputbox "Nome do Usuario 2 (Opcional):" 10 60 "lumenpink" 3>&1 1>&2 2>&3 || echo "lumenpink")
        USER2_EMAIL=$(whiptail --inputbox "Email do Usuario 2:" 10 60 "lumenpink@$DOMAIN" 3>&1 1>&2 2>&3 || echo "lumenpink@$DOMAIN")
        USER2_PASS=$(whiptail --passwordbox "Senha do Usuario 2:" 10 60 3>&1 1>&2 2>&3 || echo "")
        [ -z "$USER2_PASS" ] && USER2_PASS=$(openssl rand -hex 8)
    fi

    if [ -z "$CHOICES" ]; then
        CHOICES=$(whiptail --title "Instalação Baquara" --checklist "Módulos:" 20 78 10 \
        "CORE" "Base (Docker/Nvidia)" ON "HOMELAB" "Servidor Homelab" ON "UNIV" "Apps Univ" ON "REMOTE" "Acesso Remoto" ON "DEV" "Dev Tools" ON 3>&1 1>&2 2>&3 || echo "CORE HOMELAB")
        CHOICES=$(echo $CHOICES | sed 's/"//g')
    fi
    
    if [[ "$CHOICES" == *"HOMELAB"* ]] && [ -z "$CF_TOKEN" ]; then
        CF_TOKEN=$(whiptail --passwordbox "Cloudflare Token (para SSL Wildcard):" 10 60 3>&1 1>&2 2>&3 || echo "")
    fi
    save_config
else
    [ -z "$DOMAIN" ] && DOMAIN="lohn.in"
    [ -z "$EMAIL_GIT" ] && EMAIL_GIT="git@example.com"
    [ -z "$EMAIL_ADMIN" ] && EMAIL_ADMIN="$EMAIL_GIT"
    [ -z "$USER1_NAME" ] && USER1_NAME="lumen"
    [ -z "$USER1_EMAIL" ] && USER1_EMAIL="lumen@$DOMAIN"
    [ -z "$USER1_PASS" ] && USER1_PASS="lumen_pass_123"
    [ -z "$USER2_NAME" ] && USER2_NAME="lumenpink"
    [ -z "$USER2_EMAIL" ] && USER2_EMAIL="lumenpink@$DOMAIN"
    [ -z "$USER2_PASS" ] && USER2_PASS="lumenpink_pass_123"
    [ -z "$CHOICES" ] && CHOICES="CORE HOMELAB"
fi

# --- 2. SEGREDOS E CREDENCIAIS ---
mkdir -p "$BASE_DIR"
LDAP_BASE_DN="dc=$(echo $DOMAIN | sed 's/\./,dc=/g')"

if [ -f "$SECRETS_FILE" ]; then
    source "$SECRETS_FILE"
    [ -z "$PASS_MYSQL" ] && PASS_MYSQL="$MYSQL_ROOT_PASS"
else
    PASS_LLDAP=$(openssl rand -hex 16)
    PASS_MYSQL=$(openssl rand -hex 16)
    PASS_DNS=$(openssl rand -hex 16)
    JWT_SECRET=$(openssl rand -base64 32)
    HA_API_KEY=$(openssl rand -hex 32)
    SESSION_SECRET=$(openssl rand -hex 32)
    WEBDAV_USER="baquara"
    WEBDAV_PASS=$(openssl rand -hex 12)
    
    cat <<EOF > "$SECRETS_FILE"
JWT_SECRET="$JWT_SECRET"
HA_API_KEY="$HA_API_KEY"
MYSQL_ROOT_PASS="$PASS_MYSQL"
PASS_MYSQL="$PASS_MYSQL"
PASS_LLDAP="$PASS_LLDAP"
PASS_DNS="$PASS_DNS"
SESSION_SECRET="$SESSION_SECRET"
WEBDAV_USER="$WEBDAV_USER"
WEBDAV_PASS="$WEBDAV_PASS"
EOF
    chmod 600 "$SECRETS_FILE"
fi

cat <<EOF > "$CREDENTIALS_FILE"
==================================================
   COFRE DE SENHAS ($APP_NAME)
==================================================
[LLDAP ADMIN]    admin / $PASS_LLDAP
[DATABASE]       root  / $PASS_MYSQL
[TECHNITIUM DNS] admin / $PASS_DNS (http://IP_DO_SERVIDOR:5380)

--- USUÁRIOS SSO (LLDAP) ---
[USER 1 (Admin)] $USER1_NAME / $USER1_PASS
[USER 2 (User)]  $USER2_NAME / $USER2_PASS
==================================================
EOF
chmod 600 "$CREDENTIALS_FILE"

# --- 3. GIT & SSH ---
GIT_FULL_NAME="$GIT_NAME ($APP_NAME)"
setup_git_user() {
    local T_USER=$1; local T_HOME=$2
    if id "$T_USER" &>/dev/null; then
        sudo -u $T_USER git config --global user.name "$GIT_FULL_NAME" || true
        sudo -u $T_USER git config --global user.email "$EMAIL_GIT" || true
        sudo -u $T_USER git config --global gpg.format ssh || true
        sudo -u $T_USER git config --global commit.gpgsign true || true
        sudo -u $T_USER git config --global init.defaultBranch main || true
        local K="$T_HOME/.ssh/id_ed25519"
        if [ ! -f "$K" ]; then
            sudo -u $T_USER mkdir -p "$T_HOME/.ssh"
            sudo -u $T_USER chmod 700 "$T_HOME/.ssh"
            sudo -u $T_USER ssh-keygen -t ed25519 -C "$EMAIL_GIT" -f "$K" -N "" -q
        fi
        sudo -u $T_USER git config --global user.signingkey "$K.pub" || true
    fi
}
setup_git_user "root" "/root"
setup_git_user "$HUMAN_USER" "$HUMAN_HOME"

if [ ! -f "$BASE_DIR/.ssh_viewed" ] && [ "$SILENT_MODE" = false ]; then
    clear
    echo -e "${YELLOW}--- CHAVES SSH (Adicione no Git Server) ---${NC}"
    echo -e "${CYAN}Root:${NC}"; cat /root/.ssh/id_ed25519.pub 2>/dev/null || true
    echo -e "\n${CYAN}User ($HUMAN_USER):${NC}"; cat $HUMAN_HOME/.ssh/id_ed25519.pub 2>/dev/null || true
    echo -e "${YELLOW}-------------------------------------------${NC}"
    read -p "Pressione Enter para continuar..." || true
    touch "$BASE_DIR/.ssh_viewed"
fi

# --- 4. CORE ---
if [[ $CHOICES == *"CORE"* ]]; then
    if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
        if grep -q "DNSStubListener=yes" /etc/systemd/resolved.conf 2>/dev/null || grep -q "#DNSStubListener=yes" /etc/systemd/resolved.conf 2>/dev/null; then
            log "Liberando porta 53 para o servidor DNS Docker..."
            sed -i 's/#DNSStubListener=yes/DNSStubListener=no/' /etc/systemd/resolved.conf
            sed -i 's/DNSStubListener=yes/DNSStubListener=no/' /etc/systemd/resolved.conf
            sed -i 's/#DNS=/DNS=1.1.1.1 8.8.8.8/' /etc/systemd/resolved.conf
            systemctl restart systemd-resolved || true
        fi
    fi

    if [ -f "$SCRIPT_DIR/../shared/install_docker.sh" ]; then
        bash "$SCRIPT_DIR/../shared/install_docker.sh"
    fi
fi

# --- 5. HOMELAB (SUBIDA AUTOMÁTICA DE STACKS) ---
if [[ $CHOICES == *"HOMELAB"* ]]; then
    log "Configurando Stacks do Homelab..."

    # Executa o setup base do Dockge compartilhado
    if [ -f "$SCRIPT_DIR/../shared/run_base_containers.sh" ]; then
        bash "$SCRIPT_DIR/../shared/run_base_containers.sh"
    fi

    # Executa a criação de redes Docker
    if [ -f "$SCRIPT_DIR/stacks/create_networks.sh" ]; then
        bash "$SCRIPT_DIR/stacks/create_networks.sh"
    fi

    # Baixar mapa DERP do Headscale se necessário
    mkdir -p "$HEADSCALE_DERP_DIR"
    if [ ! -f "$HEADSCALE_DERP_FILE" ]; then
        log "Baixando mapa DERP do Headscale..."
        curl -s -f "$HEADSCALE_DERP_URL" -o "$HEADSCALE_DERP_FILE" || true
    fi

    # Injetar .env e criar diretórios de runtime (data/cache) para cada stack
    find "$SCRIPT_DIR/stacks" -mindepth 1 -maxdepth 1 -type d | while read stack; do
        mkdir -p "$stack/data" "$stack/cache"
        cat <<EOF > "$stack/.env"
APP_NAME=$APP_NAME
DOMAIN=$DOMAIN
EMAIL=$EMAIL_ADMIN
CF_TOKEN=$CF_TOKEN
JWT_SECRET=$JWT_SECRET
HA_API_KEY=$HA_API_KEY
MYSQL_ROOT_PASS=$PASS_MYSQL
LLDAP_ADMIN_PASSWORD=$PASS_LLDAP
PASS_DNS=$PASS_DNS
LDAP_BASE_DN=$LDAP_BASE_DN
SESSION_SECRET=$SESSION_SECRET
WEBDAV_USER=$WEBDAV_USER
WEBDAV_PASS=$WEBDAV_PASS
CONFIG_DIR=$SCRIPT_DIR
EOF
    done



    # Garantir permissões de escrita para usuários de contêiner não-root (UID 1000)
    log "Ajustando permissões das pastas de dados e cache das stacks..."
    chown -R 1000:1000 "$SCRIPT_DIR"/stacks/*/data "$SCRIPT_DIR"/stacks/*/cache 2>/dev/null || true

    # Subida 100% Automática das Stacks Docker Compose
    log "Iniciando compilação e subida automática de todas as Stacks..."
    find "$SCRIPT_DIR/stacks" -mindepth 1 -maxdepth 1 -type d | while read stack; do
        if [ -f "$stack/compose.yml" ]; then
            log " 🚢 Subindo stack: $(basename "$stack")..."
            (cd "$stack" && docker compose up -d --build --remove-orphans)
        fi
    done
    
    # Configurar URL pública e diretório LDAP no config.toml do Stalwart
    if [ -f "$SCRIPT_DIR/stacks/mail/data/stalwart/etc/config.toml" ]; then
        if ! grep -q "^\[directory\.lldap\]" "$SCRIPT_DIR/stacks/mail/data/stalwart/etc/config.toml"; then
            log " 📧 Configurando diretório LDAP e URL pública no Stalwart..."
            # Mudar o diretório padrão para lldap
            cat <<EOF >> "$SCRIPT_DIR/stacks/mail/data/stalwart/etc/config.toml"

[http]
url = "https://mail.$DOMAIN"

[server.http]
url = "https://mail.$DOMAIN"

[authentication.fallback-admin]
user = "admin"
secret = "$PASS_LLDAP"
EOF
            (cd "$SCRIPT_DIR/stacks/mail" && docker compose restart mail) || true
            # Criar arquivo de domínio no SnappyMail
            mkdir -p "$SCRIPT_DIR/stacks/mail/data/snappymail/_default_/domains"
            cat <<EOF > "$SCRIPT_DIR/stacks/mail/data/snappymail/_default_/domains/$DOMAIN.ini"
imap_host = "mail"
imap_port = 993
imap_secure = "ssl"
imap_short_login = Off

smtp_host = "mail"
smtp_port = 587
smtp_secure = "tls"
smtp_short_login = Off
smtp_auth = On
EOF
        fi
    fi
    sleep 5
    docker exec -d ollama ollama pull llama3 2>/dev/null || true

    # --- BOOTSTRAP DE USUÁRIOS LLDAP ---
    log "Aguardando inicialização do LLDAP para criar usuários..."
    for i in {1..30}; do
        if curl -s -o /dev/null http://127.0.0.1:17170/auth/simple/login; then
            log "LLDAP está pronto!"
            break
        fi
        sleep 2
    done

    bootstrap_lldap_user() {
        local U_NAME=$1; local U_EMAIL=$2; local U_PASS=$3; local U_GROUP=$4
        [ -z "$U_NAME" ] && return 0
        log " 👤 Criando usuário: $U_NAME ($U_EMAIL)..."
        
        # Login para obter token JWT
        local TOKEN=$(curl -s -X POST http://127.0.0.1:17170/auth/simple/login \
          -H "Content-Type: application/json" \
          -d "{\"username\": \"admin\", \"password\": \"$PASS_LLDAP\"}" | jq -r .token 2>/dev/null || echo "")
          
        if [ -n "$TOKEN" ] && [ "$TOKEN" != "null" ]; then
            # Criar Usuário via GraphQL
            curl -s -o /dev/null -X POST http://127.0.0.1:17170/api/graphql \
              -H "Authorization: Bearer $TOKEN" \
              -H "Content-Type: application/json" \
              -d "{\"query\": \"mutation { createUser(user: { id: \\\"$U_NAME\\\", email: \\\"$U_EMAIL\\\", displayName: \\\"$U_NAME\\\", firstName: \\\"$U_NAME\\\", lastName: \\\"\\\" }) { id } }\"}" || true
              
            # Definir Senha usando utilitário nativo do LLDAP
            docker exec -t ldap /app/lldap_set_password \
              --username "$U_NAME" \
              --password "$U_PASS" \
              --admin-username admin \
              --admin-password "$PASS_LLDAP" \
              --base-url http://127.0.0.1:17170 >/dev/null 2>&1 || true
              
            # Adicionar ao Grupo (1 para admins, 2 para users)
            curl -s -o /dev/null -X POST http://127.0.0.1:17170/api/graphql \
              -H "Authorization: Bearer $TOKEN" \
              -H "Content-Type: application/json" \
              -d "{\"query\": \"mutation { addUserToGroup(userId: \\\"$U_NAME\\\", groupId: $U_GROUP) { ok } }\"}" || true
        else
            warn "Não foi possível obter token do LLDAP para cadastrar $U_NAME."
        fi
    }

    if curl -s -o /dev/null http://127.0.0.1:17170/auth/simple/login; then
        # Cadastra Usuário 1 como Admin (Grupo ID 1)
        bootstrap_lldap_user "$USER1_NAME" "$USER1_EMAIL" "$USER1_PASS" 1
        # Cadastra Usuário 2 como User (Grupo ID 2)
        bootstrap_lldap_user "$USER2_NAME" "$USER2_EMAIL" "$USER2_PASS" 2
    fi

    # --- BOOTSTRAP DO TECHNITIUM DNS ---
    log "Aguardando inicialização do Technitium DNS..."
    for i in {1..30}; do
        if curl -s -o /dev/null http://127.0.0.1:5380; then
            log "Technitium DNS está pronto!"
            break
        fi
        sleep 2
    done

    if curl -s -o /dev/null http://127.0.0.1:5380; then
        log " 🌐 Configurando zona DNS wildcard automática (*.$DOMAIN)..."
        DNS_TOKEN=$(curl -s "http://127.0.0.1:5380/api/user/login?user=admin&pass=$PASS_DNS" | jq -r '.token' 2>/dev/null || echo "")
        
        if [ -n "$DNS_TOKEN" ] && [ "$DNS_TOKEN" != "null" ]; then
            # Criar Zona Primária
            curl -s -o /dev/null "http://127.0.0.1:5380/api/zones/create?token=$DNS_TOKEN&zone=$DOMAIN&type=Primary" || true
              
            # Instalar o App Split Horizon no Technitium
            log " Instalação do App Split Horizon no Technitium..."
            curl -s -o /dev/null -X POST "http://127.0.0.1:5380/api/apps/downloadAndInstall?token=$DNS_TOKEN&name=Split%20Horizon&url=https://download.technitium.com/dns/apps/SplitHorizonApp-v10.zip" || true

            # Detectar IP Local da placa física
            HOST_IP=$(ip route get 8.8.8.8 2>/dev/null | grep -oP 'src \K\S+' || ip route get 1.1.1.1 2>/dev/null | grep -oP 'src \K\S+' || hostname -I | awk '{print $1}')
            
            # Detectar IP do nó VPN do Tailscale
            VPN_IP=$(ip addr show dev tailscale0 2>/dev/null | grep -oP 'inet \K[\d.]+' || ip addr show dev wg0 2>/dev/null | grep -oP 'inet \K[\d.]+' || echo "100.64.0.10")

            # Remover registros A estáticos antigos (se existirem) para evitar conflitos de precedência com a regra APP
            curl -s -o /dev/null "http://127.0.0.1:5380/api/zones/records/delete?token=$DNS_TOKEN&zone=$DOMAIN&domain=$DOMAIN&type=A&ipAddress=$HOST_IP" || true
            curl -s -o /dev/null "http://127.0.0.1:5380/api/zones/records/delete?token=$DNS_TOKEN&zone=$DOMAIN&domain=*.$DOMAIN&type=A&ipAddress=$HOST_IP" || true

            # Montar e codificar os dados JSON para o app Split Horizon (MAPEANDO SUBREDES DIRETAMENTE)
            RECORD_DATA="{\"100.64.0.0/10\":[\"$VPN_IP\"],\"192.168.0.0/16\":[\"$HOST_IP\"],\"127.0.0.0/8\":[\"$HOST_IP\"],\"public\":[\"$HOST_IP\"]}"
            ENCODED_DATA=$(jq -rn --arg rd "$RECORD_DATA" '$rd | @uri')

            # Adicionar wildcard (*.domain) e raiz (domain) como registros APP do Split Horizon
            curl -s -o /dev/null "http://127.0.0.1:5380/api/zones/records/add?token=$DNS_TOKEN&zone=$DOMAIN&domain=*.$DOMAIN&type=APP&appName=Split%20Horizon&classPath=SplitHorizon.SimpleAddress&recordData=$ENCODED_DATA&overwrite=true" || true
            curl -s -o /dev/null "http://127.0.0.1:5380/api/zones/records/add?token=$DNS_TOKEN&zone=$DOMAIN&domain=$DOMAIN&type=APP&appName=Split%20Horizon&classPath=SplitHorizon.SimpleAddress&recordData=$ENCODED_DATA&overwrite=true" || true
              
            log "Zona primária '$DOMAIN' e registros Split Horizon wildcard (*.$DOMAIN) configurados com sucesso! (LAN: $HOST_IP | VPN: $VPN_IP)"
        else
            warn "Não foi possível obter token da API do Technitium para bootstrap DNS."
        fi
    fi
fi

# --- 6. APPS ---
if [[ $CHOICES == *"UNIV"* ]]; then
    if [ ! -f /usr/bin/zotero ]; then
        log "Instalando Zotero Desktop..."
        curl -fSL "https://www.zotero.org/download/client/dl?channel=release&platform=linux-x86_64&mode=tarball" -o /tmp/zotero.tar.bz2
        if [ -s /tmp/zotero.tar.bz2 ]; then
            rm -rf /opt/zotero; tar -xjf /tmp/zotero.tar.bz2 -C /opt/
            mv /opt/Zotero_linux-x86_64 /opt/zotero 2>/dev/null || true
            /opt/zotero/set_launcher_icon 2>/dev/null || true
            ln -sf /opt/zotero/zotero.desktop /usr/share/applications/zotero.desktop 2>/dev/null || true
            ln -sf /opt/zotero/zotero /usr/bin/zotero 2>/dev/null || true
        else
            warn "Falha ao baixar Zotero."
        fi
    fi
    if ! dpkg -s obsidian &> /dev/null; then
        log "Baixando Obsidian..."
        OBS_URL=$(curl -s https://api.github.com/repos/obsidianmd/obsidian-releases/releases/latest | jq -r '.assets[] | select(.name | endswith("_amd64.deb")) | .browser_download_url')
        if [ ! -z "$OBS_URL" ]; then
            curl -fSL "$OBS_URL" -o /tmp/obsidian.deb
            apt-get install -y /tmp/obsidian.deb && rm /tmp/obsidian.deb
        fi
    fi
fi

if [[ $CHOICES == *"DEV"* ]]; then
    if ! command -v code &> /dev/null; then
        log "Instalando VS Code..."
        curl -fSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > packages.microsoft.gpg
        install -D -o root -g root -m 644 packages.microsoft.gpg /etc/apt/keyrings/packages.microsoft.gpg
        echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" > /etc/apt/sources.list.d/vscode.list
        rm -f packages.microsoft.gpg
        apt-get update -qq && apt-get install -y code fonts-firacode
    fi
fi

if [[ $CHOICES == *"REMOTE"* ]]; then
    if ! dpkg -s chrome-remote-desktop &> /dev/null; then
        log "Instalando Remote Access..."
        curl -fSL https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb -o /tmp/chrome.deb
        apt-get install -y /tmp/chrome.deb && rm /tmp/chrome.deb
        curl -fSL https://dl.google.com/linux/direct/chrome-remote-desktop_current_amd64.deb -o /tmp/crd.deb
        apt-get install -y /tmp/crd.deb || apt-get install -f -y
        rm -f /tmp/crd.deb
    fi
    if ! dpkg -s sunshine &> /dev/null; then
        SUN_URL=$(curl -s https://api.github.com/repos/LizardByte/Sunshine/releases/latest | jq -r '.assets[] | select(.name | endswith("debian-trixie-amd64.deb")) | .browser_download_url')
        if [ -z "$SUN_URL" ]; then SUN_URL="https://github.com/LizardByte/Sunshine/releases/download/v2025.924.154138/sunshine-debian-trixie-amd64.deb"; fi
        if [ ! -z "$SUN_URL" ]; then
            curl -fSL "$SUN_URL" -o /tmp/sun.deb
            apt-get install -y /tmp/sun.deb && rm /tmp/sun.deb
            echo 'KERNEL=="uinput", SUBSYSTEM=="misc", OPTIONS+="static_node=uinput", TAG+="uaccess"' > /etc/udev/rules.d/85-sunshine-input.rules
            udevadm control --reload-rules && udevadm trigger
        fi
    fi
fi

# Updater Script Diário às 04:00 AM
cat << EOF > /usr/local/bin/baquara-updater.sh
#!/bin/bash
pgrep -x "sunshine" && exit 0; pgrep -x "obsidian" && exit 0; pgrep -x "code" && exit 0 
apt-get update -qq && apt-get dist-upgrade -y -qq && apt-get autoremove -y -qq
date +%s > /var/log/baquara_last_run
EOF
chmod +x /usr/local/bin/baquara-updater.sh
(crontab -l 2>/dev/null | grep -v "baquara-updater"; echo "0 4 * * * /usr/local/bin/baquara-updater.sh") | crontab -

# DNS Toggle Script
cat << 'EOF' > /usr/local/bin/baquara-dns
#!/bin/bash
# Baquara DNS Toggle Utility

if [ "$EUID" -ne 0 ]; then
    echo "Execute como root (sudo)."
    exit 1
fi

MODE=$1
RESOLVED_CONF="/etc/systemd/resolved.conf"

if [ "$MODE" = "local" ]; then
    echo "Configurando DNS para Technitium Local (127.0.0.1) com Fallbacks..."
    if [ -f "$RESOLVED_CONF" ]; then
        sed -i 's/^#\?DNS=.*/DNS=127.0.0.1/' "$RESOLVED_CONF"
        sed -i 's/^#\?FallbackDNS=.*/FallbackDNS=1.1.1.1 8.8.8.8/' "$RESOLVED_CONF"
        if ! grep -q "^DNS=" "$RESOLVED_CONF"; then echo "DNS=127.0.0.1" >> "$RESOLVED_CONF"; fi
        if ! grep -q "^FallbackDNS=" "$RESOLVED_CONF"; then echo "FallbackDNS=1.1.1.1 8.8.8.8" >> "$RESOLVED_CONF"; fi
        systemctl restart systemd-resolved || true
    else
        # Fallback direto em resolv.conf caso o host não use systemd-resolved
        echo -e "nameserver 127.0.0.1\nnameserver 1.1.1.1\nnameserver 8.8.8.8" > /etc/resolv.conf
    fi
    echo "✅ DNS local configurado (127.0.0.1) com redundância externa (1.1.1.1 / 8.8.8.8)!"
elif [ "$MODE" = "external" ]; then
    echo "Configurando DNS direto para Cloudflare/Google (Bypass local)..."
    if [ -f "$RESOLVED_CONF" ]; then
        sed -i 's/^#\?DNS=.*/DNS=1.1.1.1 8.8.8.8/' "$RESOLVED_CONF"
        sed -i 's/^#\?FallbackDNS=.*/FallbackDNS=1.0.0.1 8.8.4.4/' "$RESOLVED_CONF"
        if ! grep -q "^DNS=" "$RESOLVED_CONF"; then echo "DNS=1.1.1.1 8.8.8.8" >> "$RESOLVED_CONF"; fi
        if ! grep -q "^FallbackDNS=" "$RESOLVED_CONF"; then echo "FallbackDNS=1.0.0.1 8.8.4.4" >> "$RESOLVED_CONF"; fi
        systemctl restart systemd-resolved || true
    else
        # Fallback direto em resolv.conf caso o host não use systemd-resolved
        echo -e "nameserver 1.1.1.1\nnameserver 8.8.8.8" > /etc/resolv.conf
    fi
    echo "✅ DNS externo configurado diretamente!"
else
    echo "Uso: baquara-dns [local|external]"
    echo "  local    - Usa o Technitium local (127.0.0.1) com fallback externo automático em caso de falha."
    echo "  external - Ignora o Technitium e envia requisições direto para DNSs externos públicos."
fi
EOF
chmod +x /usr/local/bin/baquara-dns

# Ativar DNS local automaticamente na instalação
if [[ $CHOICES == *"HOMELAB"* ]]; then
    /usr/local/bin/baquara-dns local || true
fi

success "Operação Concluída com Sucesso!"
echo -e "${CYAN}---------------------------------------------${NC}"
echo -e "Senhas salvas em: $CREDENTIALS_FILE"
echo -e "Domínio Base:     https://$DOMAIN"
echo -e "DNS Toggle:       baquara-dns [local|external]"
echo -e "${CYAN}---------------------------------------------${NC}"