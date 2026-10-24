# Especificação Técnica — Resolução de Falhas nas Esteiras de gost e gost-ci (#37)

## 1. Contexto e Motivação
Após a consolidação da infraestrutura soberana e a renomeação da forge para `gambi.2lp.in`, as esteiras dos repositórios fundamentais `gost` e `gost-ci` apresentaram falhas de execução no Forgejo Actions:
1. No `gost-ci`, a esteira de construção de imagens (`build-images.yml`) utilizava a sintaxe de URL absoluta `uses: https://github.com/actions/checkout@v4` (incompatível com os runners locais do Forgejo), direcionava o envio para o registry legado do Docker Hub (`docker.io/lumenpink/*`) e carecia de fail-fast de credenciais soberanas.
2. No `gost`, a esteira de CI/CD tentava realizar deploy de documentação para o Codeberg Pages via force-push em branch órfã sem credenciais configuradas, falhando nos runners. O Codeberg atua estritamente como espelho de código, e a publicação da documentação deve ocorrer via Cloudflare Workers (`gost.2lp.in`).

Esta especificação formaliza os requisitos de conformidade e auditoria cruzada para assegurar que ambas as esteiras operem com estabilidade e soberania.

---

## 2. Requisitos Mandatórios

### 2.1 Conformidade do gost-ci (.forgejo/workflows/build-images.yml)
1. Todos os jobs do workflow devem utilizar estritamente a sintaxe `uses: actions/checkout@v4`.
2. As imagens compiladas pelo Kaniko devem ter como destino exclusivo o registry soberano `gambi.2lp.in/lumen/gost-ci-<nome>:<tag>`. Menções a `docker.io` ou `DOCKERHUB_*` são estritamente vedadas.
3. Cada job do Kaniko deve conter mecanismo de fail-fast que valida a presença de `GAMBI_2LP_IN_TOKEN`, abortando a compilação com código de erro caso a variável esteja vazia.
4. O repositório `gost-ci` deve conter o workflow de sincronização periódica de espelhos (`.forgejo/workflows/sync-mirrors.yml`).

### 2.2 Conformidade do gost (.forgejo/workflows/ci.yml)
1. A etapa de deploy no Codeberg Pages deve estar totalmente ausente do workflow de CI/CD.
2. O job `deploy-site` deve manter exclusivamente a publicação via Cloudflare Workers (`npx wrangler deploy`).

---

## 3. Critérios de Aceite (DD-TDD)
1. **Fase 4 (Red/Audit Test):** O script `tests/infra/test_gost_workflows_audit.sh` deve auditar os arquivos de workflow dos repositórios `gost` e `gost-ci`, validando a ausência de Docker Hub, a presença de `gambi.2lp.in`, o checkout canônico e a ausência de deploy no Codeberg Pages.
2. **Fase 7 (Mutation Test):** O script deve simular mutações em cópias temporárias dos workflows (injetando `docker.io` ou `Codeberg Pages`) e comprovar que os testes rejeitam as mutações com código de saída 1.
