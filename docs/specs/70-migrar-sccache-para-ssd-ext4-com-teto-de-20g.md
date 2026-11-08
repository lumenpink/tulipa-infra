# Especificação Técnica — Migração do Cache sccache para SSD ext4 (#70)

## 1. Contexto e Motivação
A persistência do cache do compilador `sccache` foi anteriormente configurada em `/media/hd2/forgejo-cache/sccache`, disco rígido mecânico de 5400 RPM montado via `ntfs-3g` (FUSE).
Operações concorrentes de compilação em esteiras de CI apresentaram latências proibitivas de leitura (mais de 7s por hit) e deadlocks de locks em disco que culminavam em encerramentos abruptos do daemon (`failed to fill whole buffer`).
Para sanar a degradação e estabilizar as compilações, a persistência do `sccache` deve residir no disco principal SSD em sistema de arquivos nativo `ext4` (`/var/cache/sccache`), com cota limite estipulada em 20 GB (`SCCACHE_CACHE_SIZE=20G`).

## 2. Requisitos Técnicos
1. **Configuração do Runner:**
   - Em `obizero/stacks/forgejo-runner/config.yaml.example`, atualizar o ponto de montagem do volume de `sccache` para `/var/cache/sccache:/root/.cache/sccache:rw`.
   - Atualizar a lista de `valid_volumes` para autorizar `/var/cache/sccache`.
   - Configurar o teto de cache em `container.options` com `-e SCCACHE_CACHE_SIZE=20G`.
   - Preservar os volumes de Cargo (`registry` e `git`) no HD2 para economizar espaço de downloads.
2. **Resiliência do Watchdog:**
   - Em `scripts/media-watchdog.sh`, salvaguardar a verificação de saúde do `sccache` para não interromper daemons durante compilações ativas de tarefas de CI (`FORGEJO-ACTIONS-TASK`) ou processos ativos de `cargo`.
3. **Alinhamento dos Testes:**
   - Em `tests/infra/test_forgejo_runner_cargo_cache.sh`, atualizar as asserções de teste para validar `/var/cache/sccache` no SSD, bem como os respectivos testes de mutação.

## 3. Critérios de Aceite
- `tests/infra/test_forgejo_runner_cargo_cache.sh` executado com 100% de sucesso.
- `tests/infra/test_media_manager_resilience.sh` executado com 100% de sucesso.
- Auditoria `cccp check --strict` aprovada sem violações.
