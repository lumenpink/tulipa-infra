# Especificação Técnica — Ticket #103: Padronizar `obizero/stacks` para `compose.yaml` e Remover `version:`

## 1. Contexto e Objetivos
A regra `LILYA-006 (STRICT-COMPOSE-YAML-EXTENSION)` e o Compose V2 adotam `compose.yaml` como nome canônico sem a chave obsoleta `version:`. Em `obizero/stacks/`, 10 stacks ainda usavam `compose.yml` (`ai`, `auth`, `filebrowser`, `forgejo`, `forgejo-runner`, `home`, `infra`, `media`, `storage`, `vpn`) e `media` ainda declarava `version: "3.8"`. Além disso, `/home/lumen/stacks/media/` no servidor usava `docker-compose.yml`.

## 2. Árvore de Decisões (Para a Natasha)
- **Escopo restrito a `obizero/stacks` e scripts/testes que o referenciam:**
  - `obione/stacks/` e `obitwo/stacks/` não são alterados neste ticket para manter a atomicidade.
- **Atualização em bloco dos scripts e testes:**
  - `scripts/media-manager`, `scripts/media-watchdog.sh` e `scripts/hd-automount-recovery.sh` (além dos testes em `tests/infra/` e `tests/media/`) passam a referenciar `compose.yaml` em `obizero/stacks/`.

## 3. Critérios de Aceite DD-TDD
- [x] `tests/infra/test_obizero_compose_yaml_standard.sh` valida ausência de `compose.yml`/`docker-compose.yml` e ausência de `^version:` em `obizero/stacks/*`.
- [x] Todos os testes de `tests/infra/` e `tests/media/` afetados passam após a renomeação.
