# Especificação Técnica — Ticket #96
## Padronização de `compose.yaml` nas Stacks de CD em `obizero`

### 1. Contexto e Problema
As stacks gerenciadas pelo `kombinat` em `obizero` (`mocambo`, `mail`/`lauda`, `resenha`, `joaju`) utilizavam `compose.yml` em `tulipa-infra` e no host, causando falha `compose.yaml: no such file or directory` durante o passo `[services]` do `kn delivery`.

### 2. Árvore de Decisões (Registro para a Natasha)
- **Decisão: Padronizar para `compose.yaml` todas as stacks de CD em `obizero` e atualizar os testes correspondentes**
  - Renomeados `obizero/stacks/{mocambo,mail,resenha,joaju}/compose.yml` → `compose.yaml` no `tulipa-infra` e no host `obizero`.
  - Removidos symlinks/cópias legadas `.yml` em `resenha`, `joaju` e `lacraia` no host `obizero`.
  - Atualizados `obizero/install_obizero.sh` e os scripts de teste `test_obizero_mocambo_stack.sh`, `test_obizero_resenha_stack.sh` e `test_joaju_reconciliation.sh`.
  - *Alternativa descartada:* Deixar apenas `mocambo` em `.yaml`.
  - *Motivo:* `mail` (`lauda`), `resenha` e `joaju` também possuem `[services]` no `delivery.toml` e falhariam pelo mesmo motivo na esteira.

### 3. Critérios de Aceite
- [x] `mocambo`, `mail`, `resenha` e `joaju` usam `compose.yaml` em `tulipa-infra` e em `obizero`.
- [x] `test_obizero_mocambo_stack.sh`, `test_obizero_resenha_stack.sh` e `bash -n obizero/install_obizero.sh` aprovados.
