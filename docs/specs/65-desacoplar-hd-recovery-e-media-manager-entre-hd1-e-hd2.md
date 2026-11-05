# Especificação Técnica — Ticket #65: Desacoplamento HD-Recovery e Media-Manager entre HD1 e HD2

## 1. Contexto & Objetivos
Historicamente, o disco externo `/media/hd1` (UUID: `9830CEF930CEDCFE`) concentrava todas as operações do host `obizero` (Media Center, Forgejo, Runner e Caches de CI). O disco secundário `/media/hd2` (UUID: `644808284807F796`) era reservado primariamente como repositório secundário de mídia.

Com a liberação de mais de 440 GB no HD2 e a necessidade de isolar a contenção de I/O entre os processos de compilação contínua (Rust, GCC, CI) e o streaming/transcodificação do Jellyfin e downloaders, esta especificação estabelece o **desacoplamento definitivo** entre os dois discos e a reestruturação dos mecanismos de resiliência:

1. **HD1 (`9830CEF930CEDCFE`) — Domínio de Mídia & Arquivos:**
   - Responsável por: `MEDIA_COMPOSE` (`mediacenter_data`: Jellyfin, qBittorrent, Sonarr, Radarr, Prowlarr, Unmanic) e `FILEBROWSER_COMPOSE`.
   - Eventos de desconexão/reconexão no HD1 **não afetam** o Forgejo, o Runner nem os caches de build.
2. **HD2 (`644808284807F796`) — Domínio de Desenvolvimento, Git & CI:**
   - Responsável por: `FORGEJO_COMPOSE` (dados git e banco SQLite), `RUNNER_COMPOSE`, `INFRA_COMPOSE` (`apt-cache`, `crates-cache`), `sccache` (`/media/hd2/forgejo-cache/sccache`) e acervo secundário de séries.
   - Eventos de desconexão no HD2 encerram defensivamente a Forgejo e o Runner para proteger bancos de dados e namespaces FUSE.
   - Eventos de reconexão no HD2 realizam `ntfsfix`, sanitização do `sccache` no HD2, subida ordenada da Forgejo (`--pull never`), aguardo de prontidão do registry/web, subida dos caches e runner, e reconciliação de jobs (`recover_forgejo_jobs`).
3. **Flexibilidade e Granularidade no `media-manager`:**
   - Comando `reconnect`: aceita argumentos opcionais `hd1`, `hd2` ou `all` (padrão: `all` quando nenhum especificado).
   - Comando `restart`: avalia a saúde de cada disco individualmente antes de acionar as stacks correspondentes, evitando abortar a subida de um domínio funcional se o outro estiver em falha temporária.
4. **Governança Canônica GOST 1.5.0:**
   - Todos os scripts residem em `scripts/` e são replicados em `/usr/local/bin/`.

---

## 2. Topologia e Fluxo de Eventos

```mermaid
flowchart TD
    subgraph UdevSystemd["Camada Udev / Systemd"]
        U1["hd-recovery@9830CEF930CEDCFE (HD1)"]
        U2["hd-recovery@644808284807F796 (HD2)"]
        D1["hd-disconnect@9830CEF930CEDCFE (HD1)"]
        D2["hd-disconnect@644808284807F796 (HD2)"]
    end

    subgraph ActionsHD1["Rotina HD1 (Media & Filebrowser)"]
        A_StopMedia["Parar MEDIA_COMPOSE + FILEBROWSER_COMPOSE"]
        A_StartMedia["Montar HD1 + ntfsfix + Subir MEDIA_COMPOSE + FILEBROWSER_COMPOSE (--pull never)"]
    end

    subgraph ActionsHD2["Rotina HD2 (Forgejo & CI)"]
        A_StopDev["Parar FORGEJO_COMPOSE + RUNNER_COMPOSE + INFRA_COMPOSE"]
        A_StartDev["Montar HD2 + ntfsfix + sanitize_sccache(HD2) + Subir Forgejo + Subir Caches/Runner + recover_forgejo_jobs"]
    end

    D1 --> A_StopMedia
    U1 --> A_StartMedia
    D2 --> A_StopDev
    U2 --> A_StartDev
```

---

## 3. Critérios de Aceite & Verificação DD-TDD
- [ ] Testes automatizados em `tests/infra/` validando:
  - `test_hd_automount_recovery.sh`:
    - HD1 desconecta: **apenas** `MEDIA_COMPOSE` e `FILEBROWSER_COMPOSE` são parados. `FORGEJO_COMPOSE` e `RUNNER_COMPOSE` **não** são chamados para parada.
    - HD2 desconecta: `FORGEJO_COMPOSE`, `RUNNER_COMPOSE` e `INFRA_COMPOSE` são parados defensivamente.
    - HD2 conecta: `sanitize_sccache` é executado apontando para `/media/hd2/forgejo-cache/sccache`; `recover_forgejo_jobs` é acionado após a subida do Forgejo no HD2.
    - Todos os comandos `docker compose up` mantêm estritamente `--pull never`.
  - `test_media_manager_resilience.sh`:
    - `media-manager reconnect` suporta sintaxe para reconectar `hd1`, `hd2` ou `all`.
    - Presença das checagens seguras e ausência de chamadas `docker compose ps` sem `-a`.
- [ ] Testes de mutação herméticos (Fase 7) capturando regressões nas atribuições de responsabilidade dos discos.
- [ ] Validação estrita via `bash -n` em todos os scripts canônicos.
