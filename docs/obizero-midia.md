# Stack de Mídia no `obizero`: Auto-Pause Unmanic/Jellyfin e Tuning de I/O

Documento permanente consolidado a partir do ticket #64.

## 1. Contexto

Durante a reprodução de mídia (Kodi ou Jellyfin Web), a execução concorrente de transcodificação pelo Unmanic no mesmo disco mecânico (5400 RPM) satura a fila de I/O de bloco e a CPU, causando engasgos e *buffering*.

## 2. Contrato Técnico

### 2.1 Sincronizador Jellyfin <-> Unmanic (`scripts/jellyfin-unmanic-sync.py`)
- Python 3 padrão (sem dependências pip externas, apenas `urllib.request` e `json`).
- Variáveis de ambiente:
  - `JELLYFIN_URL` (default: `http://127.0.0.1:8096`)
  - `JELLYFIN_TOKEN` (autenticação via header `Authorization: MediaBrowser Token="..."`)
  - `UNMANIC_URL` (default: `http://127.0.0.1:8888`)
  - `POLL_INTERVAL` (default: `5` segundos)
- Comportamento:
  - Consulta `/Sessions` no Jellyfin; ao detectar reprodução ativa (`NowPlayingItem != null` e `PlayState.IsPaused == false`), pausa todos os workers do Unmanic (`POST /unmanic/api/v2/workers/worker/pause/all`).
  - Retoma os workers (`POST /unmanic/api/v2/workers/worker/resume/all`) quando todas as reproduções cessam, preservando pausa manual feita na interface web.
  - Encerramento limpo via `SIGTERM` e `SIGINT`.

### 2.2 Unidade Systemd (`roles/systemd/jellyfin-unmanic-sync.service`)
- `Type=simple`, `Restart=always`, `RestartSec=10`, dependência de `docker.service`.

### 2.3 Tuning de Cgroups e I/O (`obizero/stacks/media/compose.yaml`)
- Pesos de I/O (`blkio_config.weight`) e fatias de CPU (`cpu_shares`):
  - `jellyfin`: prioridade máxima (`weight: 1000`, `cpu_shares: 1024`).
  - `qbittorrent`: prioridade moderada (`weight: 200`, `cpu_shares: 256`).
  - `unmanic`: prioridade mínima em background (`weight: 100`, `cpu_shares: 128`).
- Montagens adicionais de `/media/hd2` em modo somente leitura (`read_only: true`, `create_host_path: false`).

## 3. Verificação

- `tests/infra/test_jellyfin_unmanic_sync.sh` e `docker compose config`.
