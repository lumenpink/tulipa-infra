# Especificação: Alinhamento de Testes Legados de Cache e Runner com Persistência no HD2

- **ID do Ticket:** #69
- **Status:** Aprovado
- **Autora:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
Durante a execução do Ticket #65 (desacoplamento de discos entre HD1 e HD2), as cargas de cache de compilação, repositórios e pacotes (`crates-cache`, `apt-cache` e os caches do Forgejo Runner `actions`, `cargo` e `sccache`) foram migradas fisicamente e nos manifestos ativos de compose (`obizero/stacks/infra/compose.yml` e `obizero/stacks/forgejo-runner/compose.yml`) para a partição dedicada `/media/hd2/`.

Contudo, os testes unitários e de integração legados criados nos tickets #35, #38 e #44 (`test_forgejo_runner_cargo_cache.sh`, `test_obizero_crates_cache.sh` e `test_obizero_apt_cache.sh`) e o template `config.yaml.example` do runner continuaram com asserções estritas exigindo caminhos em `/media/hd1/`. Isso resultou na quebra da esteira de CI (Forgejo Actions) ao executar o gate de testes na branch `main`.

O objetivo desta especificação é atualizar esses três testes legados e o template de configuração para validar a persistência no `/media/hd2/`, garantindo preservação integral da proteção contra falhas de montagem (`create_host_path: false`), isolamento de mutantes e integridade dos caminhos de cache.

## 2. Requisitos Técnicos

### 2.1. Template do Forgejo Runner (`obizero/stacks/forgejo-runner/config.yaml.example`)
1. Migrar os volumes declarados em `container.options` de `/media/hd1/forgejo-cache/` para `/media/hd2/forgejo-cache/`:
   - `/media/hd2/forgejo-cache/cargo/registry:/root/.cargo/registry:rw`
   - `/media/hd2/forgejo-cache/cargo/git:/root/.cargo/git:rw`
   - `/media/hd2/forgejo-cache/sccache:/root/.cache/sccache:rw`
2. Atualizar a variável de ambiente `SCCACHE_CACHE_SIZE=100G` alinhada com a capacidade expandida do sccache.
3. Migrar os caminhos autorizados em `container.valid_volumes`:
   - `/media/hd2/forgejo-cache/cargo/registry`
   - `/media/hd2/forgejo-cache/cargo/git`
   - `/media/hd2/forgejo-cache/sccache`

### 2.2. Teste do Runner Cargo/sccache (`tests/infra/test_forgejo_runner_cargo_cache.sh`)
1. Validar no `compose.yml` o bind mount de actions: `/media/hd2/forgejo-cache/actions` com `create_host_path: false`.
2. Validar no `config.yaml.example` os binds de `cargo/registry`, `cargo/git` e `sccache` apontando para `/media/hd2/forgejo-cache/...`.
3. Validar a presença desses mesmos caminhos em `valid_volumes`.
4. Atualizar o teste de mutação para verificar a mutação de `create_host_path: false` para `create_host_path: true` sobre `/media/hd2`.
5. Manter a verificação estrita de que `/root/.cargo` (e seu subdiretório `/bin`) não seja sobreposto destrutivamente.

### 2.3. Teste do Caddy & Crates Cache (`tests/infra/test_obizero_crates_cache.sh`)
1. Validar a persistência `/media/hd2/crates-cache:/var/cache/crates-io-proxy` no `compose.yml`.
2. Atualizar o Mutante 1 para simular a remoção da linha de volume `/media/hd2/crates-cache` e confirmar a detecção de falha.

### 2.4. Teste do APT Cache (`tests/infra/test_obizero_apt_cache.sh`)
1. Validar a persistência `/media/hd2/apt-cache:/var/cache/apt-cacher-ng:rw` no `compose.yml`.
2. Atualizar o teste de mutação para simular a remoção da linha de volume `/media/hd2/apt-cache` e confirmar a detecção de falha.

## 3. Critérios de Aceitação
- `bash tests/infra/test_forgejo_runner_cargo_cache.sh` executa e passa com código de saída 0.
- `bash tests/infra/test_obizero_crates_cache.sh` executa e passa com código de saída 0.
- `bash tests/infra/test_obizero_apt_cache.sh` executa e passa com código de saída 0.
- Todos os testes de mutação (remoção de binds e relaxamento de `create_host_path`) capturam anomalias conforme esperado.
- Auditoria de integridade `cccp check --strict` sem violações.
