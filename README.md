# 🚢 Baquara Homelab: Homelab in a Box
> **Documentação elaborada com muito carinho para a Natasha.** 💖
> 
> Este documento serve como o manual definitivo de arquitetura, instalação e operação do ecossistema Baquara Homelab. Foi desenhado para ser um ambiente totalmente reprodutível, seguro e descartável.

---

## 🗺️ Visão Geral e Topologia

O Baquara Homelab é composto por uma infraestrutura distribuída em **3 nós** interconectados de forma segura através de uma rede privada VPN (Headscale/Tailscale):

```mermaid
graph TD
    Client[💻 Cliente / Navegador] -->|Acessa *.lohn.in| EdgeObione[🌐 obione: Edge Web Proxy]
    Client -->|Acessa mail-admin / headscale| EdgeObitwo[✉️ obitwo: Edge Mail Proxy]
    
    subgraph OCI_Nodes [Nós OCI Cloud - VPS]
        EdgeObione
        EdgeObitwo
    end
    
    subgraph Home_Baquara [baquara: Servidor Local - Homelab]
        CaddyLocal[Caddy Local SSL DNS-01]
        Authelia[Authelia SSO / LLDAP]
        HomeAssistant[Home Assistant Voice AI]
        OtherServices[Docs, IA, MQTT, WebDAV]
    end
    
    EdgeObione -->|Túnel VPN Seguro| CaddyLocal
    EdgeObitwo -->|Túnel VPN Seguro| Authelia
    CaddyLocal --> Authelia
    CaddyLocal --> HomeAssistant
    CaddyLocal --> OtherServices
```

### Os 3 Nós do Laboratório:
1. **🏠 `baquara` (Homelab Local):** Servidor físico central que hospeda os dados e aplicações pesadas (IA local, Home Assistant com processamento de voz acelerado por GPU, banco de dados, armazenamento Zotero e gerenciador de documentos).
2. **🌐 `obione` (OCI VPS 1):** Edge de borda pública HTTP/HTTPS (`80` / `443`). Hospeda um Blog PHP/Nginx independente e encaminha de forma segura o restante das requisições via VPN para o nó local.
3. **✉️ `obitwo` (OCI VPS 2):** Edge de correio (Stalwart Edge SMTP) exposto publicamente para recebimento de emails (`25`, `465`, `587`) e servidor de sinalização do Headscale (Finder).

---

## 🔒 Princípios de Segurança e Isolamento

* **Regra do Zero Exposed Ports:** Nenhum contêiner de aplicação expõe portas diretamente no IP de host nas máquinas. Todo tráfego HTTP/HTTPS é roteado internamente na rede Docker `public_net` e interceptado pelo Caddy Edge.
* **Isolamento de Redes:** A comunicação entre contêineres e bancos de dados ocorre na rede isolada `internal_net`. Apenas os proxies e endpoints autorizados se comunicam na `public_net`.
* **SSO Authelia Global com Injeção de Cabeçalhos:**
  As rotas sensíveis de todas as 3 máquinas são protegidas pelo **Authelia SSO** (`auth.lohn.in`). Quando autenticado, o Authelia injeta cabeçalhos HTTP seguros (`Remote-User`, `Remote-Email`) que são repassados ao backend, permitindo login único e transparente em aplicações como Webmail e Blog.

---

## 📁 Arquitetura de Pastas de 3 Camadas

Para viabilizar backups rápidos e versionamento simples, todas as stacks Docker seguem estritamente esta estrutura de diretórios:

1. **`./static/` (Versionado no Git):** Arquivos de configuração de leitura que não mudam durante a execução (ex: `Caddyfile`, `configuration.yml` do Authelia, `mosquitto.conf`).
2. **`./data/` (Ignorado no Git - Alvo de Backup):** Dados persistentes e bancos de dados criados dinamicamente pelos contêineres (ex: banco SQLite do Authelia, arquivos do WebDAV).
3. **`./cache/` (Ignorado no Git e no Backup):** Logs de depuração, arquivos temporários de renderização e cache de execução (ex: logs do Redis e do Mosquitto).

---

## 🚀 Instalação "Clica e Roda" (Homelab-in-a-Box)

Toda a infraestrutura é descartável. Se o servidor for limpo, basta clonar o repositório e executar os instaladores. Eles realizam o provisionamento de ponta a ponta sem intervenção humana.

### Executando a Instalação:

```bash
# 1. Clone o repositório em qualquer pasta do servidor
git clone https://github.com/lumenpink/baquara.git
cd baquara

# 2. Execute o instalador do nó correspondente:
# No Baquara Local:
sudo ./baquara/install_baquara.sh

# No obione:
sudo ./obione/install_obione.sh

# No obitwo:
sudo ./obitwo/install_obitwo.sh
```

### 🧹 Destruindo e Recriando (Wipe Seletivo)
Para reinstalar tudo limpando apenas os dados das stacks e caches, mas **preservando as respostas de configuração** (como token Cloudflare, domínio, usuários cadastrados):

```bash
sudo ./baquara/install_baquara.sh --wipe
```
*As respostas do usuário ficam salvas de forma segura no arquivo `/root/.baquara.conf` com permissão `600`, que é preservado durante o wipe.*

---

## ⚙️ Configurações Automáticas do Primeiro Boot (Bootstrapping)

Durante a primeira execução do `install_baquara.sh`, ocorrem as seguintes automações mágicas:

1. **Cadastro Automático de Usuários LLDAP:**
   O instalador pergunta os dados de dois usuários e faz login via API GraphQL no LLDAP para registrá-los. O **Usuário 1** é inserido no grupo administrativo (`admins`) e o **Usuário 2** no grupo de usuários comuns (`users`).
2. **Bootstrap do DNS Technitium:**
   O script faz login na API do Technitium DNS recém-iniciado, cria a zona DNS primária para o seu domínio (ex: `lohn.in`) e insere registros wildcard (`*.lohn.in`) apontando para o IP de rede local real do servidor físico.

---

## 🌐 Gerenciamento de DNS no Host (`baquara-dns`)

Para que as aplicações resolvam localmente via HTTPS, o DNS do host é modificado para apontar para `127.0.0.1` (o Technitium local) com redundância automática externa (`FallbackDNS` em `1.1.1.1` e `8.8.8.8`). Se o Technitium parar por qualquer motivo, o host não perde a rede.

Se você precisar alterar isso manualmente, o instalador disponibiliza a ferramenta:

```bash
# Usar o resolvedor DNS local do Technitium (Recomendado)
sudo baquara-dns local

# Ignorar o DNS local e usar servidores de internet públicos diretamente
sudo baquara-dns external
```

---

## 🛠️ Gerenciamento das Stacks via Dockge
Substituímos o antigo Portainer pelo **Dockge** em todas as máquinas.
- O Dockge é ultraleve (~15MB RAM) e edita arquivos `compose.yml` diretamente do disco.
- Ao abrir a aba do Dockge no Baquara (`https://dockge.lohn.in`), você pode adicionar os nós `obione` e `obitwo` usando a opção **"+ Add Server"**. Isso permite monitorar e atualizar as stacks de todas as VPS e do Homelab em uma única tela unificada.
