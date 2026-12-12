# Spec 122 — Padronização de `compose.yml` para `compose.yaml` em `obione` e `obitwo`

- **Ticket:** `#122` — `chore(stacks): padronizar compose.yml para compose.yaml no obione e obitwo`
- **Referência GOST:** Seção 7.1 do `.gost/GOST.md` (`~/stacks/<slug>/compose.yaml`, proibida a extensão `.yml`).
- **Complementa:** Ticket `#103` (que padronizou `obizero/stacks/*/compose.yaml`).

## 1. Contexto e Escopo

O nó `obizero` já estava 100% padronizado em `compose.yaml` (validado por `tests/infra/test_obizero_compose_yaml_standard.sh`), mas `obione` e `obitwo` ainda mantinham 7 arquivos com extensão legada `compose.yml`:

**`obione/stacks/` (4):**
- `obione/stacks/dns/compose.yml` -> `obione/stacks/dns/compose.yaml`
- `obione/stacks/infra/compose.yml` -> `obione/stacks/infra/compose.yaml`
- `obione/stacks/mail-relay/compose.yml` -> `obione/stacks/mail-relay/compose.yaml`
- `obione/stacks/relay/compose.yml` -> `obione/stacks/relay/compose.yaml`

**`obitwo/stacks/` (3):**
- `obitwo/stacks/blog/compose.yml` -> `obitwo/stacks/blog/compose.yaml`
- `obitwo/stacks/infra/compose.yml` -> `obitwo/stacks/infra/compose.yaml`
- `obitwo/stacks/storage/compose.yml` -> `obitwo/stacks/storage/compose.yaml`

Além dos arquivos Compose, são atualizados:
- `obione/install_obione.sh` e `obitwo/install_obitwo.sh` para checar exclusivamente `compose.yaml`.
- Os scripts em `tests/` que apontavam para o caminho `compose.yml` em `obione` e `obitwo`.
- Novo teste global `tests/infra/test_all_compose_yaml_standard.sh` cobrindo `obione`, `obitwo` e `obizero`.

## 2. Árvore de Decisão para a Natasha

- **Por que renomear todas as 7 stacks de uma vez em vez de migrar aos poucos?**
  Evita estado híbrido permanente entre nós (`obizero` em `.yaml`, `obione`/`obitwo` em `.yml`) e permite que `install_obione.sh` e `install_obitwo.sh` assumam um único nome canônico (`compose.yaml`), igual ao `obizero`.
- **Por que exigir `docker compose down` antes do `git pull` nos servidores?**
  Se o arquivo `compose.yml` for trocado por `compose.yaml` com os containers em execução, qualquer comando que ainda referencie `-f compose.yml` falha após o pull, e uma mudança de nome de projeto/arquivo durante um `up` pode gerar containers órfãos ou conflito de `container_name`. Parar a stack antes da troca garante transição limpa.
- **Por que não alterar specs antigas em `docs/specs/`?**
  Specs anteriores registram decisões históricas no momento em que foram tomadas; alterar apenas código, instaladores, testes e a spec `#122` preserva o histórico sem reescrever o passado.

## 3. Runbook de Atualização em Produção (`obione` e `obitwo`)

> **Regra obrigatória:** parar os serviços **antes** de puxar a renomeação.

### No `obione`:
```sh
cd ~/tulipa-infra/obione/stacks
for s in dns infra mail-relay relay; do
  (cd "$s" && docker compose down)
done
cd ~/tulipa-infra && git pull
cd ~/tulipa-infra/obione/stacks
for s in dns infra mail-relay relay; do
  (cd "$s" && docker compose up -d --build)
done
```

### No `obitwo`:
```sh
cd ~/tulipa-infra/obitwo/stacks
for s in blog infra storage; do
  (cd "$s" && docker compose down)
done
cd ~/tulipa-infra && git pull
mkdir -p ~/tulipa-infra/obitwo/stacks/infra/data/fera ~/tulipa-infra/obitwo/stacks/infra/data/fera-repo
cd ~/tulipa-infra/obitwo/stacks
for s in blog infra storage; do
  (cd "$s" && docker compose up -d --build)
done
```
