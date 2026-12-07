# Especificação Técnica — Ticket #62: Resiliência do Media Manager, HD Recovery sem Pull e Watchdog do Sccache

## 1. Contexto & Objetivos
Os serviços de mídia, Git (Forgejo), runner de CI e caches de compilação operam no host `obizero` com persistência alocada no disco externo `/media/hd1` (e dados estendidos em `/media/hd2`).

Para assegurar disponibilidade contínua e auto-recuperação sem intervenção manual, esta especificação estabelece três aprimoramentos críticos:
1. **Visibilidade completa no `media-manager status`:** Listagem de todos os contêineres (`-a`) com alerta explícito de status para serviços caídos, parados ou com saída em erro (`exited`, `dead`).
2. **Imunidade a timeouts no `hd-recovery`:** Bloqueio determinístico de download de imagens remotas (`--pull never`) em todos os comandos `docker compose up -d`, garantindo execução estritamente local abaixo do limite de 180 segundos.
3. **Serviço de Watchdog Contínuo:** Monitoramento em background com verificação periódica de saúde dos contêineres e mitigação proativa de deadlocks/processos zumbis no `sccache`.
4. **Governança Canônica:** Scripts versionados no `baquara-infra/scripts/` e replicados no sistema hospedeiro em `/usr/local/bin/` como arquivos físicos executáveis (sem symlinks).

---

## 2. Componentes e Topologia

```mermaid
flowchart TD
    subgraph Host["Host Obizero (/usr/local/bin)"]
        MM["media-manager (CLI status/restart/recover)"]
        HDR["hd-automount-recovery.sh (udev / systemd connect/disconnect)"]
        WD["media-watchdog.sh (Timer periódico systemd)"]
    end

    subgraph Disks["Discos Externos"]
        HD1["/media/hd1 (Forgejo, Runner, Sccache, Media)"]
        HD2["/media/hd2 (Acervo de Mídia)"]
    end

    subgraph Stacks["Docker Compose Stacks"]
        Forgejo["Forgejo + DB"]
        Runner["Forgejo Runner"]
        InfraCaches["Apt-Cache & Crates-Cache"]
        Media["Jellyfin, Sonarr, Radarr, Prowlarr, qBittorrent, etc."]
    end

    subgraph CI["Compilador & Caches"]
        Sccache["sccache daemon (/media/hd1/forgejo-cache/sccache)"]
    end

    WD -->|Verifica integridade| Disks
    WD -->|Detecta deadlocks / defunct| Sccache
    WD -->|Auto-restart containers caídos| Stacks
    HDR -->|Montagem defensiva + docker compose up --pull never| Stacks
    MM -->|docker compose ps -a com auditoria| Stacks
```

---

## 3. Detalhamento Técnico

### 3.1. `media-manager` (`scripts/media-manager`)
- **Status com `--all` (`-a`):**
  - Todas as chamadas `docker compose -f <compose> ps` passam a incluir `-a` para listar serviços parados ou encerrados.
  - Varredura de integridade: caso existam contêineres em estado diferente de `running` (ex.: `exited`, `dead`, `restarting`), o status exibe resumo de anomalias com marcação explícita `[FALHA / PARADO]` e seus respectivos códigos de saída.
- **Suporte a `--pull never` no comando `restart`:**
  - `cmd_restart` utiliza `--pull never` para religar contêineres a partir das imagens locais sem latência de download.
- **Comando `monitor` integrado:**
  - Permite invocar a rotina do watchdog sob demanda ou em loop interativo.

### 3.2. `hd-automount-recovery.sh` (`scripts/hd-automount-recovery.sh`)
- Em todos os blocos de subida de stacks (`FORGEJO_COMPOSE`, `INFRA_COMPOSE`, `RUNNER_COMPOSE`, `MEDIA_COMPOSE` para HD1 e HD2):
  - Adição mandatória de `--pull never` em cada invocação de `docker compose up -d`.
  - Preservação das rotinas defensivas de `ntfsfix`, purga de FUSE, sanitização de cache e preempção atômica de locks.

### 3.3. Watchdog e Cura de Deadlocks (`scripts/media-watchdog.sh`)
- **Verificação Prévia de Montagem:**
  - Só atua sobre as stacks caso o ponto de montagem correspondente (`/media/hd1` ou `/media/hd2`) esteja ativo e validado via `mountpoint -q` e `ls`.
- **Mitigação de Deadlock do `sccache`:**
  1. Teste de responsividade via probe com timeout estrito:
     ```bash
     timeout 5 /usr/local/bin/sccache --show-stats >/dev/null 2>&1
     ```
  2. Deteção de processos zumbis (`[sccache] <defunct>`).
  3. Ação em caso de deadlock ou zumbi:
     - Log no syslog/journald via `logger -t media-watchdog`.
     - Encerramento forçado dos processos `sccache` defuntos/travados.
     - Limpeza de arquivos de trava órfãos (`*.lock`) no diretório do sccache.
     - Notificação e liberação da fila para evitar bloqueio nas próximas compilações.
- **Auto-restart de Contêineres Caídos (com respeito a parada manual — Ticket #109):**
  - Itera sobre contêineres `dead` ou `exited` (exceto código `0` e tasks efêmeras de runner).
  - Antes de reiniciar, ignora o contêiner se houver qualquer sinal confiável de parada/pausa intencional:
    1. Label `watchdog.ignore=true` no contêiner;
    2. Arquivo marcador em `${WATCHDOG_PAUSED_DIR:-/var/lib/media-watchdog/paused}/<nome>` (para retomar, remover o arquivo e rodar `docker start <nome>`);
    3. Evento `stop` registrado pelo `dockerd` próximo ao `FinishedAt` (via `docker events --filter container=<nome> --filter event=stop`), distinguindo `docker stop` manual de quedas reais (`die`/`oom` sem `stop`).
  - **Alternativas descartadas:** (a) *Filtrar apenas por `ExitCode` 137/143* — descartada porque OOM killer e `SIGKILL` externo também produzem 137; (b) *Exigir apenas arquivo marcador/label manual* — descartada porque um `docker stop` emergencial sem marcador prévio continuaria sendo revertido em até 2 minutos.

### 3.4. Units Systemd
- `roles/systemd/media-watchdog.service`: tipo `oneshot` chamando `/usr/local/bin/media-watchdog.sh`.
- `roles/systemd/media-watchdog.timer`: ativação periódica a cada 2 minutos (`OnBootSec=1min`, `OnUnitActiveSec=2min`).

### 3.5. Replicação no Host
- Os scripts canônicos em `scripts/` são copiados diretamente para `/usr/local/bin/` com permissão `0755` (sem uso de links simbólicos).
- As units do systemd são instaladas em `/etc/systemd/system/` e ativadas via `systemctl enable --now media-watchdog.timer`.

---

## 4. Critérios de Aceite & Verificação DD-TDD
- [ ] Teste automatizado `tests/infra/test_media_manager_resilience.sh` cobrindo:
  - Validação estática e sintaxe `bash -n` dos scripts `media-manager`, `hd-automount-recovery.sh` e `media-watchdog.sh`.
  - Presença mandatória da flag `-a` em todas as consultas `docker compose ps` do `media-manager`.
  - Presença mandatória de `--pull never` em todas as invocações de subida do `hd-automount-recovery.sh`.
  - Teste hermético da rotina de cura de deadlock do `sccache` com simulação de timeout e remoção de locks.
- [ ] Testes de mutação verificando a detecção de regressões caso `--pull never` ou `-a` sejam omitidos.
- [ ] Validação estrita via `cccp check --strict`.
