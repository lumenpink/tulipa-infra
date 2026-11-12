# Especificação Técnica — Ticket #83: Centralização do Sccache via Socket UNIX e Desacoplamento de HDs Externos

- **Ticket:** [#83](https://gambi.2lp.in/lumen/tulipa-infra/issues/83)
- **Branch:** `feat/83-centralizar-sccache-no-host-via-socket-unix-e-desacoplar-de-hds-externos`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 3 (Spec & Design)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Durante operações anteriores de compilação e eventos de oscilação do disco mecânico HD2, verificou-se que o daemon do `sccache` no host entrou em estado de deadlock e virou processo zumbi. A investigação técnica revelou:
1. **Concorrência destrutiva entre daemons:** O host e os contêineres de CI do Forgejo Runner executavam servidores `sccache` independentes competindo pelo mesmo diretório `/var/cache/sccache` via bind mount. O backend de disco local do sccache não implementa travas inter-processos distribuídas, gerando arquivos `.lock` órfãos, arquivos temporários `.tmp` corrompidos e colisões de escrita.
2. **Acoplamento residual ao HD2:** Apesar da migração inicial do volume de CI no Ticket #70, os scripts `hd-automount-recovery.sh` e `sccache-prune.sh` continuavam referenciando e sanitizando `/media/hd2/forgejo-cache/sccache`.
3. **Daemon antigo herdado:** O daemon em memória no host havia sido iniciado antes da migração e continuava apontando para a partição NTFS do HD2. Quando o HD sofreu interrupção de I/O, o daemon entrou em estado `D` (*uninterruptible sleep*) no kernel.

Para sanar em definitivo esses pontos e garantir uma arquitetura sólida e previsível para a Natasha:
- Centraliza-se o servidor do `sccache` em **um único daemon gerenciado pelo systemd no host** (`sccache.service`).
- O servidor escuta em um Unix Domain Socket (`/var/cache/sccache/sccache.sock`).
- O Forgejo Runner conecta-se diretamente a esse socket compartilhado via volume bind mount, eliminando a execução de daemons duplicados dentro dos contêineres.
- Desacopla-se 100% o `sccache` de qualquer disco USB externo (`/media/hd1` ou `/media/hd2`).

---

## 2. Requisitos Técnicos e Arquitetura

### 2.1 Unidade Systemd do Sccache Central (`roles/systemd/sccache.service`)
- Tipo: `Type=forking`
- Usuário/Grupo: `User=lumen`, `Group=lumen`
- Diretório de trabalho e variáveis:
  - `SCCACHE_DIR=/var/cache/sccache`
  - `SCCACHE_CACHE_SIZE=20G`
  - `SCCACHE_SERVER_UDS=/var/cache/sccache/sccache.sock`
- Comandos:
  - `ExecStart=/usr/local/bin/sccache --start-server`
  - `ExecStartPost=/bin/chmod 777 /var/cache/sccache/sccache.sock`
  - `ExecStop=/usr/local/bin/sccache --stop-server`
  - `Restart=on-failure`
  - `RestartSec=3s`

### 2.2 Compartilhamento com o Forgejo Runner
- Em `obizero/stacks/forgejo-runner/config.yaml.example` e na configuração ativa do host (`/home/lumen/stacks/forgejo-runner/config.yaml`):
  - Injetar no `container.options`:
    - `-v /var/cache/sccache:/root/.cache/sccache:rw`
    - `-e SCCACHE_DIR=/root/.cache/sccache`
    - `-e SCCACHE_SERVER_UDS=/root/.cache/sccache/sccache.sock`
    - `-e RUSTC_WRAPPER=/usr/local/bin/sccache`
  - Remover a variável redundante `SCCACHE_SERVER_PORT=4227`, pois a comunicação agora é puramente via Unix Domain Socket local.

### 2.3 Desacoplamento Absoluto de HDs Externos
- **`scripts/hd-automount-recovery.sh`:**
  - Remover qualquer menção ou sanitização de `sccache` associada ao HD2 (`$MOUNT_POINT/forgejo-cache/sccache`).
  - Não interferir nem parar o daemon do `sccache` em eventos de desconexão de HD.
- **`scripts/sccache-prune.sh`:**
  - Definir `SCCACHE_TARGET_DIR="${SCCACHE_TARGET_DIR:-/var/cache/sccache}"`.
  - Remover dependência de montagem do `HD2_MOUNT`.
  - Ajustar o teto preventivo para a cota real de 20 GB: `MAX_SIZE_KB=18874368` (18 GB) e `TARGET_SIZE_KB=15728640` (15 GB).
- **Limpeza no HD2:**
  - Purgar o diretório residual `/media/hd2/forgejo-cache/sccache`.

### 2.4 Watchdog e Variáveis Globais de Ambiente
- Em `scripts/media-watchdog.sh`:
  - Utilizar `SCCACHE_SERVER_UDS="${SCCACHE_SERVER_UDS:-/var/cache/sccache/sccache.sock}"`.
  - Utilizar `systemctl restart sccache.service` em caso de detecção de falha.

---

## 3. Matriz de Rastreabilidade DD-TDD

| Requisito | Arquivo Afetado | Teste Automatizado |
| :--- | :--- | :--- |
| Unit Systemd do Sccache | `roles/systemd/sccache.service` | `tests/infra/test_sccache_central_service.sh` |
| Runner via Socket UNIX | `obizero/stacks/forgejo-runner/config.yaml.example` | `tests/infra/test_forgejo_runner_cargo_cache.sh` |
| Desacoplamento no Recovery | `scripts/hd-automount-recovery.sh` | `tests/infra/test_hd_automount_recovery.sh` |
| Prune no SSD com cota 20G | `scripts/sccache-prune.sh` | `tests/infra/test_sccache_prune.sh` |
