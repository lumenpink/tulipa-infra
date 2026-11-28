# Spec #97 — Sincronizar stacks de `obizero` e `obitwo` com produção

- **Ticket:** `#97`
- **Escopo:** `obizero/stacks/{forgejo-runner,gossnab,lacraia,mail,resenha}/`, `obitwo/stacks/{fuxico,infra}/`, `tests/infra/`

## Contexto e Árvore de Decisões
Os `compose.yaml`/`compose.yml` de produção em `obizero` e `obitwo` tinham divergido do repositório `tulipa-infra` (`gossnab` sem `env_file`/chaves, `mail` com domínio/imagem antiga, `lacraia` e `resenha` ainda apontando para `lumenpink/*`, `obitwo/fuxico` na porta `3035` em vez de `3033`, `obitwo/infra` sem `JOAJU_DOMAIN`).
- **Escolha adotada:** sincronizar os arquivos de produção sanitizando segredos (`RELAY_USER`, `RELAY_PASSWORD`, `DOCKER_AUTH_CONFIG` via variáveis de ambiente), preservando as decisões arquiteturais do repositório (`forgejo:10.0.1` + `/srv/forgejo-db`, `joaju`, descomissionamento do `dockge` e `ai`/`home`) e atualizando os testes de contrato em `tests/infra/`.
- **Alternativa descartada:** commitar credenciais literais ou sobrescrever contratos arquiteturais não executados em produção.
