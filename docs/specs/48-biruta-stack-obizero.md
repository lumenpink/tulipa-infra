# Especificação: Integração da Stack Biruta no Obizero, Caddy e Authelia

- **ID do Ticket:** #48
- **Status:** Concluído
- **Autor:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
A aplicação Biruta provê visualização e agregação de telemetria do cluster Baquara.
Para disponibilizar o serviço de forma segura no nó `obizero`, é necessário:
1. Declarar a stack declarativa em `obizero/stacks/biruta/compose.yaml`.
2. Publicar o vhost `biruta.lohn.in` com terminação TLS e proxy reverso no Caddy do `obizero`.
3. Proteger o acesso ao Biruta via Authelia Single Sign-On (SSO) com política restrita exclusivamente à usuária `lumen` e sessão estendida (`remember_me: '90d'`).
4. Desenvolver suíte automatizada de validação em `tests/infra/test_obizero_biruta_stack.sh`.

## 2. Requisitos Técnicos
1. **Composição Docker (`obizero/stacks/biruta/compose.yaml`):**
   - Serviço `biruta` com imagem `biruta:latest`.
   - Montagem do volume `/home/lumen/telemetria:/vault:rw`.
   - Conexão à rede `public_net`.
   - Healthcheck ativo no endpoint de manifesto (`manifest=1`).
2. **Roteamento de Borda (`obizero/stacks/infra/static/caddy/Caddyfile`):**
   - Vhost canônico `biruta.{$DOMAIN:lohn.in}`.
   - Proteção `import authelia_auth`.
   - Proxy reverso direcionado para `biruta:8080`.
3. **Autenticação e Controle de Acesso (`configuration.yml` do Authelia):**
   - Regra de acesso para o domínio `biruta.lohn.in`.
   - Sujeito restrito estritamente a `user:lumen`.
   - Configuração de sessão de longa duração (`remember_me: '90d'`).
4. **Testes e Validação:**
   - Script de teste `tests/infra/test_obizero_biruta_stack.sh` para auditoria sintática e de configuração.

## 3. Critérios de Aceitação & Rastreabilidade DD-TDD
- [x] **Fase 1 - Ticket:** Criado ticket #48 no Forgejo (`lumen/baquara-infra`).
- [x] **Fase 2 - Branch:** Criada branch dedicada `feat/48-biruta-infra`.
- [x] **Fase 3 - Doc/Spec:** Especificação formal elaborada neste documento.
- [x] **Fase 4 - Red Test:** Validação prévia de ausência da stack do Biruta e rotas no Caddy/Authelia.
- [x] **Fase 5 - Green Implement:** Implementação do compose, vhost Caddy, regras Authelia e suíte de teste.
- [x] **Fase 6 - Refactor:** Registro formal em CHANGELOG e padronização.
- [x] **Fase 7 - Mutation Test:** Verificação de sensibilidade e testes mutantes.
- [x] **Fase 8 - Quality Gate:** Auditoria `cccp check --strict` e 28 suítes verdes.
- [x] **Fase 9 - Close:** Merge via `cccp merge` e fechamento do ticket.
