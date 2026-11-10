# Especificação Técnica — Remoção Global de Permissions Incompatíveis com Forgejo (#36)

- **ID do Ticket:** #36
- **Status:** Aprovado
- **Autora:** Lumen
- **Alinhamento:** GOST 1.5.0 / Forgejo Actions

## 1. Contexto & Motivação
O Forgejo Actions runner rejeita e polui logs quando encontra diretivas `permissions:` nos workflows (como `permissions: contents: write`). No ecossistema independente hospedado no Forgejo (`gambi.2lp.in`), a execução ocorre sob contexto autônomo com tokens locais, dispensando e tornando inválida a sintaxe específica do GitHub Actions.

## 2. Escopo da Auditoria e Saneamento
A auditoria e remoção de `permissions:` abrangeu 21 repositórios do ecossistema Baquara/Lumen:
1. **Piloto & Ferramental Central:** `lauda`, `cccp`
2. **Aplicações Primárias:** `ayvu`, `joaju`, `lacraia`, `navalha`, `resenha`
3. **Módulos Joaju:** `joaju-csv`, `joaju-lirica`, `joaju-pedigree`, `joaju-slides`, `joaju-table`, `joaju-unfurl`, `joaju-web`
4. **Serviços de Apoio:** `hendu`, `kvant`, `mandu`, `mayak`, `mocambo`, `svyaz`, `tatupeba`

## 3. Requisitos Técnicos
1. **Auditoria Automatizada Global:**
   - Criar teste `tests/infra/test_workflows_no_permissions.sh` que varra todos os repositórios em `/home/lumen/src/*` e garanta que nenhum workflow em `.forgejo/workflows/*.yml` ou `*.yaml` contenha `permissions:`.
2. **Sensibilidade a Mutações:**
   - O teste deve simular a injeção acidental de um bloco `permissions:` em arquivo temporário e confirmar sua rejeição obrigatória.
3. **Conclusão e Encerramento:**
   - Registrar no changelog e fechar formalmente o ticket orquestrador #36.
