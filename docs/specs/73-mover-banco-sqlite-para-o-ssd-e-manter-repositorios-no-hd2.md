# Especificação Técnica — Ticket #73: Migração do SQLite do Forgejo para o SSD e Manutenção de Repositórios no HD2

- **Ticket:** [#73](https://gambi.2lp.in/lumen/baquara-infra/issues/73)
- **Branch:** `feat/73-mover-banco-sqlite-para-o-ssd-e-manter-repositorios-no-hd2`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 9 (Concluído)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Atualmente, o banco de dados relacional SQLite da forja (`gambi.2lp.in`), contendo issues, pull requests, credenciais, metadados de branches e estado de execuções do Forgejo Actions, residia diretamente no disco externo HD2 montado com o driver NTFS-3G em `/media/hd2/forgejo/data/forgejo.db`.

A execução de bancos SQLite transacionais sob FUSE (`ntfs-3g`) em discos de 5400 RPM acarreta:
1. **Gargalo de Latência e I/O:** O overhead de locking (`-shm`) e escrita adiantada em log (`-wal`) em NTFS sobrecarrega o barramento USB 3.0 e concorre com operações de compilação do Forgejo Runner e caches.
2. **Risco de Corrupção em Desconexões USB:** Quedas ou resets transitórios de barramento USB enquanto há transações abertas em NTFS podem corromper as páginas do SQLite ou travar o processo em *uninterruptible sleep* (`D`).

Para imunizar a forja e conferir alta performance transacional sem saturar o armazenamento do SSD raiz (`/`):
- O banco de dados SQLite (`forgejo.db`) é migrado para a partição SSD local em sistema de arquivos nativo EXT4 sob `/srv/forgejo-db/`.
- Os repositórios Git (`forgejo-repositories`), objetos pesados LFS, pacotes e anexos permanecem no HD2 (`/media/hd2/forgejo`), que possui mais de 400 GB livres disponíveis para crescimento orgânico de código.

---

## 2. Requisitos Arquiteturais e Contratos Técnicos

### 2.1 Manifestos Docker Compose (`obizero/stacks/forgejo/compose.yml`)
1. **Volume Persistente no SSD:**
   - Declarar bind mount dedicado para o diretório do banco SQLite no SSD:
     ```yaml
     - type: bind
       source: /srv/forgejo-db
       target: /var/lib/forgejo/db
       bind:
         create_host_path: true
     ```
2. **Configuração de Caminho via Ambiente:**
   - Injetar variável de ambiente nativa do Forgejo para apontar o caminho do banco:
     ```yaml
     - FORGEJO__database__PATH=/var/lib/forgejo/db/forgejo.db
     ```
3. **Preservação dos Volumes no HD2:**
   - Manter binds do HD2 com proteção estrita contra falso diretório local:
     ```yaml
     - type: bind
       source: /media/hd2/forgejo
       target: /mnt/hd/forgejo
       bind:
         create_host_path: false
     - type: bind
       source: /media/hd2/forgejo/custom
       target: /data/gitea
       bind:
         create_host_path: false
     ```

### 2.2 Rotina de Backup a Quente (`scripts/backup_forgejo.sh`)
- Atualizar a resolução do banco SQLite:
  - Definir prioridade para `FORGEJO_DB="${FORGEJO_DB:-/srv/forgejo-db/forgejo.db}"`.
  - Manter fallback transparente para `/media/hd2/forgejo/data/forgejo.db` (e `$FORGEJO_DIR/data/forgejo.db`).
  - Manter resolução do `app.ini` a partir de `/media/hd2/forgejo/custom/conf/app.ini` (e `$FORGEJO_DIR/custom/conf/app.ini`).

### 2.3 Recuperação e Watchdog (`scripts/hd-automount-recovery.sh`)
- Manter monitoramento do ponto de montagem `/media/hd2` como dependência indispensável para os repositórios da forja e runner, registrando o desacoplamento do banco de dados no SSD.

---

## 3. Critérios de Aceite e Verificação DD-TDD

- [x] Fase 4 (Red Test): O teste `tests/infra/test_forgejo_db_ssd_migration.sh` falha ao detectar que o compose do Forgejo não possui o bind mount `/srv/forgejo-db`, que a variável `FORGEJO__database__PATH` está ausente ou que o script de backup não prioriza o SSD.
- [x] Fase 5 (Green Implement): Com as alterações no `compose.yml` e em `scripts/backup_forgejo.sh`, a suíte passa com 100% GREEN.
- [x] Fase 6 (Refactor): Os caminhos e permissões são validados sem quebra de retrocompatibilidade para execuções herméticas.
- [x] Fase 7 (Mutation): Mutante removendo a variável `FORGEJO__database__PATH` ou o mount do SSD é imediatamente detectado e reprovado pelo teste.
- [x] Fase 8 (Quality Gate): Validação com `docker compose config` e suíte de testes de backup e stack Forgejo.
