# Especificação: Persistência de Cache e Artefatos Rust no HD1 para o Forgejo Runner

- **ID do Ticket:** #35
- **Status:** Aprovado
- **Autora:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
A esteira de integração contínua (CI/CD) do Forgejo Runner compila com frequência binários pesados em Rust (como CCCP, Mandu, Muiraquitã, etc.).
O download repetitivo de crates do crates.io e a recompilação integral de objetos intermediários degradam o tempo de execução e consomem espaço crítico na partição raiz `/` (SSD de sistema operacional).
O disco secundário `/media/hd1` dispõe de centenas de gigabytes livres. O objetivo é persistir o cache de dependências Cargo e os objetos compilados via `sccache` no `/media/hd1`, preservando o toolchain nativo e protegendo o sistema contra falhas de montagem de disco.

## 2. Requisitos Técnicos
1. **Preservação de Toolchain:**
   - O volume montado NÃO pode mascarar `/root/.cargo/bin`.
   - A montagem de dependências deve ser granular: `/media/hd1/forgejo-cache/cargo/registry:/root/.cargo/registry:rw` e `/media/hd1/forgejo-cache/cargo/git:/root/.cargo/git:rw`.
2. **Compilação Incremental Compartilhada (`sccache`):**
   - Configurar Mozilla `sccache` montando `/media/hd1/forgejo-cache/sccache:/root/.cache/sccache:rw`.
   - Injetar variáveis de ambiente `SCCACHE_DIR=/root/.cache/sccache` e `SCCACHE_CACHE_SIZE=50G` em `container.options`.
3. **Cache de Actions:**
   - Persistir o cache de workflows em `/media/hd1/forgejo-cache/actions:/cache:rw` na stack compose do runner.
4. **Proteção contra Falha de Montagem de Disco:**
   - Adicionar `create_host_path: false` no bind mount do `compose.yml` para evitar criação inadvertida de pastas na partição `/` caso o HD1 esteja ausente.
5. **Autorização Estrita no Runner:**
   - Todos os caminhos de montagem devem ser expressamente permitidos em `container.valid_volumes`.

## 3. Critérios de Aceitação
- Teste automatizado `tests/infra/test_forgejo_runner_cargo_cache.sh` executado e aprovado com 100% de sucesso.
- Manifestos `compose.yml` e `config.yaml.example` contendo as diretivas corretas.
- Diretórios criados no host em `/media/hd1/forgejo-cache` com permissões adequadas.
