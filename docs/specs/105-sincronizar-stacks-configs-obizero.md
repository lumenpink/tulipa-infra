# Especificação Técnica — Ticket #105: Sincronizar Stacks e Configs Estáticas de `obizero`

## 1. Contexto e Objetivos
Reconciliar as divergências entre o ambiente ativo em `/home/lumen/stacks` no servidor `obizero` e o repositório `tulipa-infra/obizero/stacks`, dando precedência ao servidor onde há mudanças reais de produção, sem reintroduzir segredos hardcoded nem regressões legadas (`Baquara`/`Dockge`).

## 2. Árvore de Decisões (Para a Natasha)
- **`forgejo-runner`, `mail`, `homepage` permanecem com a versão do repo:**
  - As cópias em `/home/lumen/stacks` continham credenciais em texto puro (`DOCKER_AUTH_CONFIG`, `RELAY_USER`/`RELAY_PASSWORD`) e referências antigas a `Baquara`/`Dockge`. O repo já usa `.env` e `Tulipa`.
- **`forgejo/compose.yml` adota a versão do servidor:**
  - `code.forgejo.org/forgejo/forgejo:17.0.0` com `FORGEJO__webhook__ALLOWED_HOST_LIST=external,private,gossnab.lohn.in,gossnabd`, sem o bind `/srv/forgejo-db`.
- **`joaju/compose.yaml` adota a versão do servidor:**
  - `lumenpink/joaju-web:latest` (daemon Axum puro), removendo os serviços `kroki` e `kroki-mermaid`.
- **`infra/static/caddy/Caddyfile` adota a versão do servidor:**
  - Inclui o bloco `mocambo.{$DOMAIN:lohn.in}`, `resenha:3030` e `ai.{$DOMAIN:lohn.in}` via `baquara_ui:8080`, mantendo o vocabulário saneado (`Cofre Autônomo` no lugar de termos de dominação).
- **`auth/static/authelia/configuration.yml`:**
  - Incorpora a regra `bypass` do servidor para `biruta.lohn.in` (`^/.*\?(.*&)?(manifest|icon|sw)=.*$`).
- **`ai/compose.yml` e `home/compose.yml`:**
  - Removidos os serviços `voiceprint` e `compreface`, não utilizados no servidor.

## 3. Critérios de Aceite DD-TDD
- [ ] `tests/infra/test_obizero_stacks_sync.sh` valida o alinhamento das stacks e configs acima.
- [ ] `tests/infra/test_vocabulary_sanitization.sh` e `lunokhod check --strict --lang pt-br` passam sem violações.
