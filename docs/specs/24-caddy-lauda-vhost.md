# Especificação Técnica: Vhost e Roteamento Lauda no Caddy do Obizero

**ID do Ticket:** #24  
**Norma:** GOST 1.4.0 (DD-TDD)  
**Status:** Concluído (Fase 9)  
**Responsável:** Lumen Pink / Antigravity  

---

## 1. Visão Geral e Motivação

O serviço Lauda (`lauda-server`) opera no host Obizero na porta 8432 dentro da rede interna Docker, fornecendo endpoints de sincronização de correio, CalDAV, CardDAV, regras de filtro e aplicação web estática (`/srv/lauda-app`).

Para garantir reprodutibilidade e gestão declarativa da infraestrutura, o proxy reverso Caddy do Obizero (`obizero/stacks/infra/static/caddy/Caddyfile`) deve conter canonicamente a declaração do domínio `lauda.{$DOMAIN:lohn.in}`.

---

## 2. Requisitos Arquiteturais e Contratos

### 2.1. Bloco de Vhost
- **Domínio:** `lauda.{$DOMAIN:lohn.in}`
- **Controle de Acesso:** `import vpn_only` (restrição a VPN Tailscale, localhost e redes internas).

### 2.2. Roteamento do Backend (@server)
- **Caminhos:** `/api/*`, `/auth/*`, `/events`, `/contacts*`, `/mailboxes*`, `/messages*`, `/rules*`, `/compose`, `/caldav*`, `/carddav*`, `/.well-known/*`.
- **Destino:** `reverse_proxy lauda-server:8432`.

### 2.3. Aplicação Web e Ativos Estáticos
- **Raiz:** `root * /srv/lauda-app`
- **Servidor de Arquivos:** `file_server`
- **Fallback SPA:** `try_files {path} /index.html`

---

## 3. Critérios de Aceite
1. Caddyfile do Obizero adaptável via `caddy adapt` sem erros de sintaxe.
2. Bloco `lauda.{$DOMAIN:lohn.in}` contendo `import vpn_only`.
3. Seletor de rotas apontando para `lauda-server:8432`.
4. Teste automatizado `tests/infra/test_obizero_lauda_caddy.sh` cobrindo todas as asserções e mutações.
5. Conformidade Gosplan estrita de 100% via `cccp check --strict`.

---

## 4. Registro de Encerramento (Fase 9)
- Teste Vermelho validado com falha em todas as 5 asserções principais.
- Implementação verde no Caddyfile do Obizero validada via `caddy adapt`.
- Testes de mutação verificados com rejeição de vpn_only ausente e porta incorreta.
- Quality Gate aprovado com todos os 8 testes de infraestrutura passando 100% verde.

