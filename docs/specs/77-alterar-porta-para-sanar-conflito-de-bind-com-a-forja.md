# Especificação Técnica — Ticket #77: Alterar Porta da Resenha para Sanar Conflito com a Forja

- **Ticket:** [#77](https://gambi.2lp.in/lumen/baquara-infra/issues/77)
- **Branch:** `fix/77-alterar-porta-para-sanar-conflito-de-bind-com-a-forja`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Concluído / Validado (Fase 9: Finish)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

No nó `obizero`, tanto a stack `forgejo` (`obizero/stacks/forgejo/compose.yml`) quanto a stack `resenha` (`obizero/stacks/resenha/compose.yml`) configuravam o bind da porta `3030` no host:
- `forgejo`: `ports: ["3030:3000", "2222:22"]`
- `resenha`: `ports: ["3030:3030"]`

Essa sobreposição causava erro fatal de bind de socket (`bind: address already in use`) ao inicializar ou reiniciar ambos os contêineres simultaneamente.

Esta especificação define a realocação canônica da porta da Resenha para a porta `3035`, garantindo desimpedimento de portas, integridade de roteamento no Caddy Edge e atualização dos testes automatizados.

---

## 2. Requisitos Arquiteturais e Contrato

### 2.1 Stack Resenha (`obizero/stacks/resenha/compose.yml`)
- **Mapeamento de portas:** Mudar de `3030:3030` para `3035:3035`.
- **Variáveis de Ambiente:**
  - `RESENHA_PORT=3035`
  - `RESENHA_BIND=0.0.0.0`
- **Healthcheck:**
  - `test: ["CMD-SHELL", "curl -f http://localhost:3035/healthz || exit 1"]`

### 2.2 Roteamento Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)
- O bloco `resenha.{$DOMAIN:lohn.in}` deve encaminhar para o upstream na nova porta interna:
  ```caddyfile
  resenha.{$DOMAIN:lohn.in} {
      import vpn_only
      reverse_proxy resenha:3035
  }
  ```

### 2.3 Integração com Fuxico (`obitwo/stacks/fuxico/compose.yml`)
- Alinhar a URL padrão da API de Resenha para `http://100.69.210.39:3035`.

### 2.4 Validação Automatizada (`tests/infra/test_obizero_resenha_stack.sh`)
- Asserções estáticas devem verificar estritamente `3035:3035` no compose e `reverse_proxy resenha:3035` no Caddyfile.
- Asserções devem reprovar a existência de `3030:3030` ou `resenha:3030`.

---

## 3. Critérios de Aceite (DD-TDD)

- [x] Fase 4 (Red Test): O teste `tests/infra/test_obizero_resenha_stack.sh` atualizado falha ao detectar que a stack ainda aponta para `3030`.
- [x] Fase 5 (Green Implement): As alterações em `resenha/compose.yml`, `caddy/Caddyfile` e `fuxico/compose.yml` fazem o teste passar com 100% de sucesso.
- [x] Fase 6 (Refactor): Nenhum resquício de `resenha:3030` permanece no repositório.
- [x] Fase 7 (Mutation): Mutante artificial de porta diferente de `3035` é imediatamente capturado pelo teste.
- [x] Fase 8 (Quality Gate): Verificação estrita sem erros de lint e validação via `bash -n`.
