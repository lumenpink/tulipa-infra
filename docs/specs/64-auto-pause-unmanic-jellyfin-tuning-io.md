# Especificação Técnica: Auto-Pause do Unmanic no Jellyfin e Tuning de I/O na Stack de Mídia

- **Ticket**: [#64](https://gambi.2lp.in/lumen/baquara-infra/issues/64)
- **Status**: Concluído / Validado
- **Data**: 2026-11-04
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Durante a reprodução de mídia em clientes como Kodi ou Jellyfin Web, a execução concorrente de tarefas pesadas de transcodificação pelo Unmanic (FFmpeg com filtros de normalização e muxing) no mesmo disco mecânico (5400 RPM) provoca saturação na fila de I/O de bloco e contenção de CPU. Esse gargalo induz engasgos (*stuttering*), aumento no tempo de *buffering* e degradação na experiência de visualização.

O ticket #64 define as seguintes soluções integradas para o homelab Baquara no nó `obizero`:
1. **Sincronizador Jellyfin <-> Unmanic (`jellyfin-unmanic-sync`)**:
   - Um monitor autônomo e de baixo consumo que consulta a API `/Sessions` do Jellyfin.
   - Pausa imediatamente todos os workers do Unmanic via API v2 (`POST /unmanic/api/v2/workers/worker/pause/all`) ao detectar reprodução ativa (`NowPlayingItem != null` e `PlayState.IsPaused == false`).
   - Retoma automaticamente os workers (`POST /unmanic/api/v2/workers/worker/resume/all`) assim que todas as reproduções cessam.
   - Mantém estado de rastreamento para **não** despausar indevidamente o Unmanic caso ele tenha sido pausado manualmente pela operadora na interface web.
2. **Serviço do Systemd (`jellyfin-unmanic-sync.service`)**:
   - Unidade de serviço resiliente, com reinício automático e execução em segundo plano.
3. **Tuning de Cgroups e Prioridades de Bloco/CPU (`obizero/stacks/media/compose.yml`)**:
   - Definição estrita de pesos de I/O (`blkio_config.weight`) e fatias de processamento (`cpu_shares`):
     - `jellyfin`: prioridade máxima (`weight: 1000`, `cpu_shares: 1024`).
     - `qbittorrent`: prioridade moderada (`weight: 200`, `cpu_shares: 256`).
     - `unmanic`: prioridade mínima em background (`weight: 100`, `cpu_shares: 128`).
   - Montagens adicionais de `/media/hd2` em modo de leitura protegida (`read_only: true`, `create_host_path: false`).

---

## 2. Contrato Técnico

### 2.1 Sincronizador (`scripts/jellyfin-unmanic-sync.py`)
- Python 3 padrão (sem dependências externas pip, apenas `urllib.request` e `json`).
- Respeita variáveis de ambiente:
  - `JELLYFIN_URL` (default: `http://127.0.0.1:8096`)
  - `JELLYFIN_TOKEN` (chave de autenticação via header `Authorization: MediaBrowser Token="..."`)
  - `UNMANIC_URL` (default: `http://127.0.0.1:8888`)
  - `POLL_INTERVAL` (default: `5` segundos)
- Encerramento limpo via tratamento de sinais `SIGTERM` e `SIGINT`.

### 2.2 Unidade de Serviço (`roles/systemd/jellyfin-unmanic-sync.service`)
- `Type=simple`, `Restart=always`, `RestartSec=10`.
- Dependência declarada de `docker.service`.

### 2.3 Stack de Mídia (`obizero/stacks/media/compose.yml`)
- Declaração de `blkio_config` e `cpu_shares` para `jellyfin`, `qbittorrent` e `unmanic`.
- Preservação da sintaxe validada via `docker compose config`.

## 3. Checklist GOST DD-TDD
- [x] **Fase 1: Ticket** — Ticket #64 aberto no Forgejo e mapeado.
- [x] **Fase 2: Branch** — Branch `feat/64-auto-pause-do-unmanic-durante-reproducao-no-jellyfin-e-tuning-de-io` criada.
- [x] **Fase 3: Spec** — Documento técnico redigido.
- [x] **Fase 4: Red Test** — Criado `test_jellyfin_unmanic_sync.sh` falho.
- [x] **Fase 5: Green Implement** — Sincronizador, systemd unit e tuning de compose implementados.
- [x] **Fase 6: Mutation Test** — 4 mutantes de contrato testados e neutralizados.
- [x] **Fase 7: Changelog** — Atualizado CHANGELOG.md com nova feature.
- [x] **Fase 8: Quality Gate** — Testes automatizados 100% aprovados.
- [x] **Fase 9: Finish & Close** — Fechamento canônico e mesclagem.
