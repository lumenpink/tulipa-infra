# Especificação Técnica — Ticket #95
## Padronização de `compose.yaml` nas Stacks `fuxico` e `tatupeba` (`obitwo`)

### 1. Contexto e Problema
O `kombinat` executa deploys remotos esperando `~/stacks/<slug>/compose.yaml` (conforme norma LILYA-006). No nó `obitwo` e no repositório `tulipa-infra`, as stacks `fuxico` e `tatupeba` ainda usavam `compose.yml`, causando falha no `kn delivery` (`open /home/ubuntu/stacks/tatupeba/compose.yaml: no such file or directory`).

### 2. Árvore de Decisões (Registro para a Natasha)
- **Decisão: Renomear `compose.yml` para `compose.yaml` em `obitwo/stacks/{fuxico,tatupeba}` e aceitar ambos no `install_obitwo.sh`**
  - *Alternativa descartada:* Alterar o `kombinat` para tentar `.yml` e `.yaml`.
  - *Motivo:* A norma LILYA-006 proíbe `.yml` para arquivos Docker Compose. Alinhar as stacks e o instalador para `.yaml` (mantendo fallback de detecção no `install_obitwo.sh` para as demais stacks legadas de `obitwo` como `blog` e `infra`) preserva a conformidade sem quebrar o provisionamento existente.

### 3. Critérios de Aceite
- [x] `obitwo/stacks/fuxico/compose.yaml` e `obitwo/stacks/tatupeba/compose.yaml` versionados.
- [x] `obitwo/install_obitwo.sh` suporta `compose.yaml`.
- [x] `docker compose config` válido para ambos os arquivos.
