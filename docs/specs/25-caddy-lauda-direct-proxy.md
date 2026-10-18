# Especificação Técnica: Simplificação do Vhost Lauda para Proxy Reverso Direto no Caddy do Obizero

**ID do Ticket:** #25  
**Norma:** GOST 1.4.0 (DD-TDD)  
**Status:** Concluído (Fase 9)  
**Responsável:** Lumen Pink / Antigravity  

---

## 1. Visão Geral e Motivação

Anteriormente (Ticket #24), o Caddy no Obizero dividia o tráfego do vhost `lauda.{$DOMAIN:lohn.in}` entre ativos estáticos hospedados no sistema de arquivos do host (`/srv/lauda-app`) e requisições de backend encaminhadas para `lauda-server:8432`.

Com a implementação do Ticket #79 no repositório `lauda`, o contêiner `lauda-server` passou a empacotar e servir nativamente a aplicação SPA da Web (`site/app`) através de `tower-http` a partir do diretório `/app/web` (`LAUDA_WEB_DIR`), mantendo precedência estrita para todas as rotas da API, CalDAV, CardDAV e autenticação.

Dessa forma, o vhost no Caddy do Obizero deve ser simplificado para um proxy reverso unificado direto para `lauda-server:8432`, eliminando dependências do filesystem do host (`/srv/lauda-app`) e viabilizando atualizações 100% autônomas via Watchtower.

---

## 2. Requisitos Arquiteturais e Contratos

### 2.1. Bloco de Vhost
- **Domínio:** `lauda.{$DOMAIN:lohn.in}`
- **Controle de Acesso:** `import vpn_only` (restrição a VPN Tailscale, localhost e redes internas).
- **Proxy Direto:** `reverse_proxy lauda-server:8432` como único manipulador de requisições.
- **Expurgo de Diretivas Obsoletas:**
  - Remoção de matcher de rotas `@server path ...`.
  - Remoção de diretivas `root * /srv/lauda-app`, `file_server` e `try_files {path} /index.html`.

---

## 3. Critérios de Aceite

1. Caddyfile do Obizero adaptável via `caddy adapt` sem erros de sintaxe.
2. Bloco `lauda.{$DOMAIN:lohn.in}` contendo exclusivamente `import vpn_only` e `reverse_proxy lauda-server:8432`.
3. Ausência de referências a `/srv/lauda-app` no vhost do Lauda.
4. Teste automatizado `tests/infra/test_obizero_lauda_caddy.sh` cobrindo todas as novas asserções e mutações.
5. Conformidade Gosplan estrita de 100% via `cccp check --strict`.

---

## 4. Registro de Fases DD-TDD

- [x] **Fase 1 (Ticket):** Ticket #25 aberto no Codeberg / CCCP.
- [x] **Fase 2 (Branch):** Branch `refactor/25-caddy-lauda-direct-proxy` criada a partir da `main`.
- [x] **Fase 3 (Spec):** Especificação técnica formalizada neste documento.
- [x] **Fase 4 (Red Test):** Teste atualizado exigindo proxy reverso direto e rejeitando diretivas legadas (`/srv/lauda-app`), falhando contra o Caddyfile antigo com STATUS: RED.
- [x] **Fase 5 (Green Implement):** Caddyfile simplificado e teste passando verde (`reverse_proxy lauda-server:8432`).
- [x] **Fase 6 (Refactor):** Vhost enxuto e alinhado com a convenção dos demais serviços do Obizero.
- [x] **Fase 7 (Mutation Test):** Verificação de sensibilidade e detecção de mutações aprovada (sem vpn_only, porta incorreta e reintrodução de /srv/lauda-app).
- [x] **Fase 8 (Quality Gate):** Todos os 8 testes de infraestrutura e `cccp check --strict` executados com 100% de conformidade.
- [x] **Fase 9 (Finish & Close):** Reconciliação, merge via CCCP e fechamento do ticket.
