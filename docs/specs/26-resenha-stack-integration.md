# Especificação Técnica: Integração da Stack Resenha no Obizero e Caddy

**ID do Ticket:** #26  
**Norma:** GOST 1.4.0 (DD-TDD)  
**Status:** Em Implementação (Fase 3: Spec)  
**Responsável:** Lumen Pink / Antigravity  

---

## 1. Visão Geral e Motivação

O **`resenha`** é o subsistema editorial e microserviço em Rust para extração DOM, sanitização e destilação de artigos em Markdown estrito com metadados e preservação do link original.

Para disponibilizar o serviço na infraestrutura do homelab e integrá-lo de forma canônica ao host **Obizero**, este ticket implementa:
1. A definição declarativa da stack em `obizero/stacks/resenha/compose.yml`.
2. O vhost público e proxy reverso no Caddyfile do Obizero (`obizero/stacks/infra/static/caddy/Caddyfile`).
3. Suíte de testes de integração automatizada em `tests/infra/test_obizero_resenha_stack.sh`.

---

## 2. Requisitos Arquiteturais e Contratos

### 2.1. Definição da Stack Docker (`obizero/stacks/resenha/compose.yml`)
- **Serviço:** `resenha`
- **Imagem:** `lumenpink/resenha:latest`
- **Porta:** `3030:3030`
- **Redes:** Conectado à rede externa `public_net` para comunicação com o proxy Caddy.
- **Ambiente:**
  - `RESENHA_PORT=3030`
  - `RESENHA_BIND=0.0.0.0`
  - `RUST_LOG=info`
- **Healthcheck:**
  - Teste: `curl -f http://localhost:3030/healthz || exit 1`
  - Intervalo: 30s, Timeout: 3s, Retentativas: 3.
- **Rótulos:** `com.centurylinklabs.watchtower.enable=true` para atualizações automáticas via Watchtower.

### 2.2. Configuração de Roteamento no Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)
- **Domínios:** `resenha.2lp.in, resenha.lumen.pink, resenha.{$DOMAIN:lohn.in}`
- **Destino:** `reverse_proxy resenha:3030`
- **Acesso:** Público (IndieWeb / A Banca), sem restrição de VPN.

---

## 3. Critérios de Aceite
1. Arquivo `obizero/stacks/resenha/compose.yml` sintaticamente válido.
2. Vhost `resenha.2lp.in, resenha.lumen.pink, resenha.{$DOMAIN:lohn.in}` presente no Caddyfile do Obizero apontando para `resenha:3030`.
3. Script de teste de contrato `tests/infra/test_obizero_resenha_stack.sh` aprovado em 100%.
4. Caddyfile adaptável via `caddy adapt` sem erros de sintaxe.
5. Conformidade Gosplan estrita de 100% via `cccp check --strict`.
