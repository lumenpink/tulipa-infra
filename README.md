# 🚢 Baquara: Homelab in a Box & Ecossistema de IA
> **Documentação elaborada com muito carinho para a Natasha.** 💖
> 
> O **Baquara** é o nosso ecossistema privado (e por consequência nossa IA privada também).
> Este documento serve como o manual definitivo de arquitetura, topologia, instalação e operação da infraestrutura. Foi desenhado para ser um ambiente totalmente reprodutível, seguro e descartável.

---

## 🗺️ Visão Geral e Topologia

A infraestrutura do Baquara é distribuída em nós interconectados de forma segura através de uma rede privada VPN (Headscale/Tailscale), batizados com trocadilhos do universo Star Wars:

```mermaid
graph TD
    Client[💻 Cliente / Navegador] -->|Acessa *.lohn.in| EdgeObione[🌐 obione: Edge Web Proxy]
    Client -->|Acessa serviços de borda / VPN| EdgeObitwo[✉️ obitwo: Edge Proxy / Services]
    
    subgraph OCI_Nodes [Nós OCI Cloud - VPS]
        EdgeObione
        EdgeObitwo
    end
    
    subgraph Home_Obizero [obizero: Servidor Local - Homelab]
        CaddyLocal[Caddy Local SSL DNS-01]
        Authelia[Authelia SSO / LLDAP]
        HomeAssistant[Home Assistant Voice AI]
        MediaCenter[Jellyfin & Mediacenter Stack]
        OtherServices[Docs, IA Privada, MQTT, WebDAV]
    end
    
    EdgeObione -->|Túnel VPN Seguro| CaddyLocal
    EdgeObitwo -->|Túnel VPN Seguro| Authelia
    CaddyLocal --> Authelia
    CaddyLocal --> HomeAssistant
    CaddyLocal --> MediaCenter
    CaddyLocal --> OtherServices
```

### Os Nós do Cluster:
1. **🏠 `obizero` (Servidor Local / Homelab Central):**  
   Nó físico central (anteriormente chamado de *baquara*). Hospeda a IA privada Baquara, dados centrais, stacks de mídia com aceleração por GPU (Jellyfin, Seerr, *arr), Home Assistant com processamento de voz, bancos de dados, armazenamento Zotero, gerenciador de documentos e a **Central de E-mail (`docker-mailserver`)** com a esteira de Milters em Rust:
   - **`papeli`**: Envelopamento MJML responsivo e assinaturas corporativas inteligentes.
   - **`ishcondidim`**: Autocrypt Level 1 server-side com OpenPGP transparente (Ed25519/X25519) e decriptação automática.
   - **`webmail`**: Interface web ultraleve via SnappyMail.
2. **🌐 `obione` (OCI VPS 1):**  
   Edge de borda pública HTTP/HTTPS (`80` / `443`), blog e **Servidor Split-Horizon DNS (`dnsmasq`)** autoritativo da malha:
   - **`infra`**: Caddy Edge (`80`/`443`) com HTTPS automático e Dockge (`5001`).
   - **`dns`**: Container `dnsmasq` escutando na interface Tailscale (`100.124.111.43:53`), resolvendo os domínios `lohn.in`, `2lp.in` e `lumen.pink` para nós da VPN e repassando requisições externas para `1.1.1.1`/`8.8.8.8`.
   - **`mail-relay`**: Postfix Relay e encaminhamentos seguros.
3. **✉️ `obitwo` (OCI VPS 2):**  
   Edge e nó de serviços de nuvem na OCI. Totalmente modularizado em stacks atômicas no Dockge conectadas via rede `public_net`:
   - **`infra`**: Caddy Edge (`80`/`443`) com HTTPS automático e painel central Dockge (`5001`).
   - **`mail-relay`**: SMTP Postfix Store-and-Forward na porta 25 pública com fila de 5 dias, encaminhando para o `obizero` via Tailscale.
   - **`blog`**: IndieInABox Web/Cron, Syncthing, Watcher de git sync automático, Gemini (Agate) e Gopher.
   - **`fuxico`**: File Vault e encurtador de URLs seguro com uploads de grande porte (512 MB).
   - **`joaju`**: Compilador e playground acadêmico com renderização vetorial e diagramas via gateway Kroki.
   - **`tatupeba`**: Daemon de sincronização bibliográfica entre Zotero, Obsidian e Joaju (porta interna `3001`).

---

## ✉️ Arquitetura de Correio Híbrido (Store-and-Forward + Homelab)

O sistema de mensageria combina a alta disponibilidade de uma VPS na nuvem com a privacidade e soberania do servidor local:

```mermaid
sequenceDiagram
    autonumber
    actor Sender as 🌐 Remetente Externo
    participant Relay as ✉️ obitwo (SMTP Relay :25)
    participant VPN as 🔒 Tailscale VPN
    participant DMS as 🏠 obizero (Docker Mailserver)
    participant Milters as 🦀 Milters Rust (Papeli + Ishcondidim)
    participant Mailbox as 📥 Dovecot / Maildir (Local)

    Sender->>Relay: Envia E-mail (Porta 25 pública)
    Note over Relay: Se obizero estiver offline,<br/>guarda em fila por até 5 dias!
    Relay->>VPN: Encaminha via túnel IP 100.69.210.39
    VPN->>DMS: Entrega segura no Postfix Local (:25)
    DMS->>Milters: Processa cabeçalhos e corpo MIME
    Note over Milters: 1. Papeli: Aplica template MJML / Assinatura<br/>2. Ishcondidim: Autocrypt PGP / Decifra incoming
    Milters-->>DMS: Mensagem enriquecida e segura
    DMS->>Mailbox: Entrega final no Maildir local
```

---

## 🔒 Princípios de Segurança e Isolamento

* **Regra do Zero Exposed Ports:** Nenhum contêiner de aplicação expõe portas diretamente no IP de host nas máquinas. Todo tráfego HTTP/HTTPS é roteado internamente na rede Docker `public_net` e interceptado pelo Caddy Edge.
* **Isolamento de Redes:** A comunicação entre contêineres e bancos de dados ocorre na rede isolada `internal_net`. Apenas os proxies e endpoints autorizados se comunicam na `public_net`.
* **SSO Authelia Global com Injeção de Cabeçalhos:**
  As rotas sensíveis são protegidas pelo **Authelia SSO** (`auth.lohn.in`). Quando autenticado, o Authelia injeta cabeçalhos HTTP seguros (`Remote-User`, `Remote-Email`) que são repassados ao backend, permitindo login único e transparente em aplicações como Webmail e Blog.

---

## 📁 Arquitetura de Pastas de 3 Camadas

Para viabilizar backups rápidos e versionamento simples, todas as stacks Docker seguem estritamente esta estrutura de diretórios:

1. **`./static/` (Versionado no Git):** Arquivos de configuração de leitura que não mudam durante a execução (ex: `Caddyfile`, `configuration.yml` do Authelia, `mosquitto.conf`).
2. **`./data/` (Ignorado no Git - Alvo de Backup):** Dados persistentes e bancos de dados criados dinamicamente pelos contêineres (ex: banco SQLite do Authelia, arquivos do WebDAV).
3. **`./cache/` (Ignorado no Git e no Backup):** Logs de depuração, arquivos temporários de renderização e cache de execução (ex: logs do Redis e do Mosquitto).

---

## 🚀 Instalação "Clica e Roda" (Homelab-in-a-Box)

Toda a infraestrutura é descartável. Se o servidor for limpo, basta clonar o repositório e executar os instaladores correspondentes:

### Executando a Instalação:

```bash
# 1. Clone o repositório
git clone https://github.com/lumenpink/baquara-infra.git
cd baquara-infra

# 2. Execute o instalador do nó correspondente:
# No obizero (Servidor Físico Local):
sudo ./obizero/install_obizero.sh

# No obione (OCI VPS 1):
sudo ./obione/install_obione.sh

# No obitwo (OCI VPS 2):
sudo ./obitwo/install_obitwo.sh
```

### 🧹 Destruindo e Recriando (Wipe Seletivo)
Para reinstalar tudo limpando apenas os dados das stacks e caches no nó local `obizero`, mas **preservando as respostas de configuração** (como token Cloudflare, domínio, usuários cadastrados):

```bash
sudo ./obizero/install_obizero.sh --wipe
```
*As respostas do usuário ficam salvas de forma segura no arquivo `/root/.baquara.conf` com permissão `600`, que é preservado durante o wipe.*

---

## ⚙️ Configurações Automáticas do Primeiro Boot (Bootstrapping)

Durante a primeira execução do `install_obizero.sh`, ocorrem as seguintes automações:

1. **Cadastro Automático de Usuários LLDAP:**
   O instalador pergunta os dados de dois usuários e faz login via API GraphQL no LLDAP para registrá-los. O **Usuário 1** é inserido no grupo administrativo (`admins`) e o **Usuário 2** no grupo de usuários comuns (`users`).
---

## 🌐 Arquitetura Split-Horizon DNS no `obione`

O cluster utiliza **Split-Horizon DNS** provido pelo container `dnsmasq` rodando no nó **`obione`** (`100.124.111.43`):

* **Privacidade e Isolamento:** O `dnsmasq` escuta exclusivamente no IP de Tailscale (`100.124.111.43:53`), não expondo a porta 53 para a internet pública e mantendo conformidade com a *Regra do Zero Exposed Ports*.
* **Resolução Local da Malha:** Mapeia todos os subdomínios dos nós internos (`lohn.in`, `2lp.in`, `lumen.pink`) para seus respectivos IPs da VPN Tailscale.
* **Encaminhamento Recursivo Upstream:** Qualquer domínio fora da malha corporativa (ex: `google.com`, `github.com`) é repassado automaticamente para os servidores públicos `1.1.1.1` e `8.8.8.8`.
* **Tailscale Split DNS:** As regras de Split DNS no Tailscale direcionam consultas de `lohn.in`, `2lp.in` e `lumen.pink` diretamente para o `obione`. Dessa forma, mesmo que o homelab local (`obizero`) esteja desligado ou em manutenção, a resolução de nomes da VPN e o acesso aos demais nós da nuvem nunca são interrompidos.

---

## 🛠️ Gerenciamento das Stacks via Dockge
Substituímos o antigo Portainer pelo **Dockge** em todas as máquinas.
- O Dockge é ultraleve (~15MB RAM) e edita arquivos `compose.yml` diretamente do disco.
- Ao abrir o Dockge no `obizero`, você pode adicionar os nós `obione` e `obitwo` usando a opção **"+ Add Server"**. Isso permite monitorar e atualizar as stacks de todas as VPS e do Homelab em uma única tela unificada.

---

## 📄 Licença

Este projeto é software livre e de código aberto distribuído sob a licença **GPL-3.0-or-later**:

| Componente | Licença | Arquivo |
| :--- | :--- | :--- |
| **Infraestrutura e Automações** | GPL-3.0-or-later | [`LICENSE`](LICENSE) |
| **Logotipos e Identidade** | CC-BY-ND-4.0 | [`LICENSE-LOGO`](LICENSE-LOGO) |
| **Mídias e Ilustrações** | CC-BY-SA-4.0 | [`LICENSE-MEDIA`](LICENSE-MEDIA) |

