#!/bin/bash
# Baquara Tags Manager (GitHub API Edition)
# Busca a verdadeira "Latest Release" com 100% de precisão.

BASE_DIR="/data"

# Mapeamento 1: Variável -> Imagem do Docker
declare -A IMAGES=(
    ["OLLAMA_TAG"]="ollama/ollama"
    ["WEBUI_TAG"]="ghcr.io/open-webui/open-webui"
    ["LLDAP_TAG"]="lldap/lldap"
    ["AUTHELIA_TAG"]="authelia/authelia"
    ["HA_TAG"]="ghcr.io/home-assistant/home-assistant"
    ["NPM_TAG"]="jc21/nginx-proxy-manager"
    ["HOMEPAGE_TAG"]="ghcr.io/gethomepage/homepage"
    ["TECHNITIUM_TAG"]="technitium/dns-server"
    ["PIPER_TAG"]="rhasspy/wyoming-piper"
    ["WHISPER_TAG"]="rhasspy/wyoming-whisper"
    ["PAPERLESS_TAG"]="ghcr.io/paperless-ngx/paperless-ngx"
    ["STALWART_TAG"]="stalwartlabs/stalwart"
    ["TMAIL_TAG"]="linagora/tmail-web"
    ["PORTAINER_TAG"]="portainer/portainer-ce"
    ["DOCKGE_TAG"]="louislam/dockge"
)

# Mapeamento 2: Variável -> Repositório do GitHub (A Fonte da Verdade)
declare -A GITHUB_REPOS=(
    ["OLLAMA_TAG"]="ollama/ollama"
    ["WEBUI_TAG"]="open-webui/open-webui"
    ["LLDAP_TAG"]="lldap/lldap"
    ["AUTHELIA_TAG"]="authelia/authelia"
    ["HA_TAG"]="home-assistant/core"
    ["NPM_TAG"]="jc21/nginx-proxy-manager"
    ["HOMEPAGE_TAG"]="gethomepage/homepage"
    ["TECHNITIUM_TAG"]="TechnitiumSoftware/DnsServer"
    ["PIPER_TAG"]="rhasspy/wyoming-piper"
    ["WHISPER_TAG"]="rhasspy/wyoming-whisper"
    ["PAPERLESS_TAG"]="paperless-ngx/paperless-ngx"
    ["STALWART_TAG"]="stalwartlabs/mail-server"
    ["PORTAINER_TAG"]="portainer/portainer"
    ["DOCKGE_TAG"]="louislam/dockge"
)

# Cores
GREEN='\033[1;32m'; BLUE='\033[1;34m'; YELLOW='\033[1;33m'; RED='\033[1;31m'; NC='\033[0m'

if ! command -v jq &> /dev/null; then
    echo -e "${RED}Erro: 'jq' não instalado. Rode: sudo apt install jq${NC}"
    exit 1
fi

get_latest_tag() {
    local var_name=$1
    local gh_repo=${GITHUB_REPOS[$var_name]}
    local tag=""

    # 1. Tenta obter a "Latest Release" oficial via GitHub API
    if [ ! -z "$gh_repo" ]; then
        tag=$(curl -s "https://api.github.com/repos/$gh_repo/releases/latest" | jq -r '.tag_name // empty' 2>/dev/null)
    fi

    # 2. Fallback para Docker Hub (se o Github falhar ou não existir)
    if [ -z "$tag" ]; then
        local image=${IMAGES[$var_name]}
        local repo=$image
        
        # Ignora GHCR aqui, pois o Docker Hub não os hospeda
        if [[ "$repo" != ghcr.io/* ]]; then
            [[ "$repo" != *\/* ]] && repo="library/$repo"
            local tags=$(curl -s "https://hub.docker.com/v2/repositories/$repo/tags?page_size=100&ordering=last_updated" | jq -r '.results[].name // empty' 2>/dev/null)
            
            # Filtro estrito: Só aceita Versões Semânticas Limpas (ex: 1.2.3 ou v1.2.3)
            tag=$(echo "$tags" | grep -E "^v?[0-9]+\.[0-9]+(\.[0-9]+)?$" | head -n 1)
        fi
    fi
    
    # 3. Tratamento de Formato (Remover o 'v' do início)
    # Exemplo: O Github do Portainer devolve 'v2.21.0', mas a tag no DockerHub é '2.21.0'.
    if [[ "$var_name" == "OLLAMA_TAG" || "$var_name" == "NPM_TAG" || "$var_name" == "AUTHELIA_TAG" || "$var_name" == "LLDAP_TAG" || "$var_name" == "PORTAINER_TAG" || "$var_name" == "STALWART_TAG" ]]; then
        tag=${tag#v}
    fi

    echo "${tag:-N/A}"
}

get_current_tag() {
    local var_name=$1
    local current=$(grep -h "^${var_name}=" "$BASE_DIR"/stacks/*/.env 2>/dev/null | head -n 1 | cut -d'=' -f2)
    echo "${current:-N/A}"
}

set_new_tag() {
    local var_name=$1
    local new_tag=$2
    for env_file in "$BASE_DIR"/stacks/*/.env; do
        if [ -f "$env_file" ]; then
            if grep -q "^${var_name}=" "$env_file"; then
                sed -i "s/^${var_name}=.*/${var_name}=${new_tag}/" "$env_file"
            else
                echo "${var_name}=${new_tag}" >> "$env_file"
            fi
        fi
    done
}

restart_containers() {
    echo -e "\n${BLUE}>>> Aplicando Atualizações nos Containers...${NC}"
    for stack in "$BASE_DIR"/stacks/*/; do
        if [ -f "${stack}compose.yml" ]; then
            stack_name=$(basename "$stack")
            echo -e "${YELLOW}Atualizando stack: $stack_name${NC}"
            (cd "$stack" && docker compose down && docker compose pull && docker compose up -d)
        fi
    done
    echo -e "${BLUE}>>> Limpando imagens órfãs (Lixo espacial)...${NC}"
    docker image prune -a -f
    echo -e "${GREEN}Tudo atualizado e rodando!${NC}"
}

# ==========================================================
# COMANDOS DA CLI
# ==========================================================

cmd_check() {
    echo -e "${BLUE}Verificando a nuvem (Via GitHub / DockerHub)...${NC}\n"
    printf "%-20s | %-15s | %-15s | %s\n" "SERVIÇO" "TAG ATUAL" "TAG NUVEM" "STATUS"
    printf "%-20s | %-15s | %-15s | %s\n" "--------------------" "---------------" "---------------" "--------"
    
    for VAR in "${!IMAGES[@]}"; do
        IMG="${IMAGES[$VAR]}"
        CURRENT=$(get_current_tag "$VAR")
        LATEST=$(get_latest_tag "$VAR")
        
        if [ "$CURRENT" == "N/A" ]; then
            STATUS="${YELLOW}Não configurado${NC}"
        elif [ "$CURRENT" == "$LATEST" ]; then
            STATUS="${GREEN}Atualizado${NC}"
        else
            STATUS="${RED}Update Disponível!${NC}"
        fi
        
        printf "%-20s | %-15s | %-15s | %b\n" "$VAR" "$CURRENT" "$LATEST" "$STATUS"
    done
}

cmd_update() {
    local TARGET_VAR=$1
    local DID_UPDATE=false

    for VAR in "${!IMAGES[@]}"; do
        if [ ! -z "$TARGET_VAR" ] && [ "$VAR" != "$TARGET_VAR" ]; then continue; fi
        
        LATEST=$(get_latest_tag "$VAR")
        CURRENT=$(get_current_tag "$VAR")
        
        if [ ! -z "$LATEST" ] && [ "$LATEST" != "N/A" ] && [ "$CURRENT" != "$LATEST" ]; then
            echo -e "Atualizando ${YELLOW}$VAR${NC} de [${RED}$CURRENT${NC}] para [${GREEN}$LATEST${NC}]"
            set_new_tag "$VAR" "$LATEST"
            DID_UPDATE=true
        fi
    done

    if [ "$DID_UPDATE" = true ]; then
        restart_containers
    else
        echo -e "${GREEN}Nada para atualizar.${NC}"
    fi
}

case "$1" in
    check)      cmd_check ;;
    update-all) cmd_update ;;
    update)     
        if [ -z "$2" ]; then echo "Uso: baquara_tags update <VARIAVEL_TAG>"; exit 1; fi
        cmd_update "$2" 
        ;;
    *)
        echo -e "Ferramenta de Gerenciamento de Tags - Baquara"
        echo -e "Uso:"
        echo -e "  baquara_tags ${GREEN}check${NC}              (Mostra versões atuais vs nuvem)"
        echo -e "  baquara_tags ${YELLOW}update-all${NC}         (Atualiza todas as tags no .env, recria containers e limpa lixo)"
        echo -e "  baquara_tags ${YELLOW}update OLLAMA_TAG${NC}  (Atualiza apenas um serviço específico)"
        ;;
esac
