# Caches do `obizero` (crates.io, APT e `sccache`)

Documento permanente consolidado a partir dos tickets #38, #44, #68 e #83.

---

## 1. Pull-Through Cache para `crates.io` (#38)

Proxy cache transparente e offline-first (`ravenexp/crates-io-proxy`) no `obizero` (stack `infra`), persistindo pacotes em `/media/hd1/crates-cache` e servindo via Caddy sob `crates.2lp.in` e `crates.lohn.in`.

### 1.1 Serviço Docker (`obizero/stacks/infra/compose.yaml`)
- **Serviço / Container:** `crates-cache` (`ravenexp/crates-io-proxy:latest`), `restart: always`.
- **Redes:** `internal_net` e `public_net`.
- **Volume:** `/media/hd1/crates-cache:/var/cache/crates-io-proxy`.
- **Variáveis:** `CRATES_IO_PROXY_URL=https://crates.2lp.in/`, `CRATES_IO_PROXY_CACHE_DIR=/var/cache/crates-io-proxy`, `CRATES_IO_PROXY_CACHE_TTL=86400`.

### 1.2 Caddy e DNS Split-Horizon
- **Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`):** vhosts `crates.2lp.in, crates.{$DOMAIN:lohn.in}` com `reverse_proxy crates-cache:3080`, sem restrições de bloqueio para acesso de runners internos e nós da malha.
- **DNS (`obione/stacks/dns/static/dnsmasq.conf`):** `host-record=crates.2lp.in,100.69.210.39,fd7a:115c:a1e0::b432:d227`.

### 1.3 Configuração nos Clientes Cargo
```toml
[source.crates-io]
replace-with = "sovereign-crates"

[source.sovereign-crates]
registry = "sparse+https://crates.2lp.in/"
```

- Verificação: `tests/infra/test_obizero_crates_cache.sh`.

---

## 2. Pull-Through Cache APT (`.deb`) (#44)

Proxy cache transparente com `apt-cacher-ng` no `obizero` (stack `infra`) para isolar pipelines de CI e builds de containers contra instabilidades de espelhos externos (`deb.debian.org`).

### 2.1 Serviço Docker (`obizero/stacks/infra/compose.yaml`)
- **Serviço / Container:** `apt-cache` (`./apt-cache` / `gambi.2lp.in/lumen/apt-cache:latest`), `restart: always`.
- **User:** `1000:1000`.
- **Portas:** `3142:3142`.
- **Redes:** `internal_net` e `public_net`.
- **Volume:** `/media/hd2/apt-cache:/var/cache/apt-cacher-ng:rw` (atualizado de `hd1` para `hd2` na migração de cache).

### 2.2 Caddy e Consumo na CI
- **Caddy:** vhosts `apt.2lp.in, apt.{$DOMAIN:lohn.in}` com `import vpn_only` e `reverse_proxy apt-cache:3142`.
- **Forgejo Runner (`obizero/stacks/forgejo-runner/config.yaml.example`):** `-e http_proxy=http://172.17.0.1:3142`.
- **Clientes APT:** `Acquire::http::Proxy "http://172.17.0.1:3142";`.
- Verificação: `tests/infra/test_obizero_apt_cache.sh`.

---

## 3. `sccache` Centralizado via Socket UNIX e Rotina Preventiva (`sccache-prune`) (#68, #83)

### 3.1 Contexto e Decisão Arquitetural (#83)
Executar servidores `sccache` independentes entre host e containers causava colisões de escrita, arquivos `.lock`/`.tmp` órfãos e deadlocks (`D state`) quando acoplado a discos USB externos. Para eliminar concorrência destrutiva e acoplamento a HDs externos:
- O servidor `sccache` roda como **único daemon gerenciado pelo systemd no host** (`sccache.service`), escutando em Unix Domain Socket (`/var/cache/sccache/sccache.sock`) no SSD (`/var/cache/sccache`).
- O Forgejo Runner conecta-se via volume bind mount do socket compartilhado, 100% desacoplado de `/media/hd1` e `/media/hd2`.

### 3.2 Unidade Systemd (`roles/systemd/sccache.service`)
- `Type=forking`, `User=lumen`, `Group=lumen`.
- `SCCACHE_DIR=/var/cache/sccache`, `SCCACHE_CACHE_SIZE=20G`, `SCCACHE_SERVER_UDS=/var/cache/sccache/sccache.sock`.
- `ExecStart=/usr/local/bin/sccache --start-server`, `ExecStartPost=/bin/chmod 777 /var/cache/sccache/sccache.sock`, `ExecStop=/usr/local/bin/sccache --stop-server`.
- `Restart=on-failure`, `RestartSec=3s`.

### 3.3 Integração com Forgejo Runner e Watchdog
- `obizero/stacks/forgejo-runner/config.yaml.example` injeta em `container.options`:
  - `-v /var/cache/sccache:/root/.cache/sccache:rw`
  - `-e SCCACHE_DIR=/root/.cache/sccache`
  - `-e SCCACHE_SERVER_UDS=/root/.cache/sccache/sccache.sock`
  - `-e RUSTC_WRAPPER=/usr/local/bin/sccache`
- `scripts/media-watchdog.sh` utiliza `SCCACHE_SERVER_UDS="${SCCACHE_SERVER_UDS:-/var/cache/sccache/sccache.sock}"` e `systemctl restart sccache.service` em falhas.
- `scripts/hd-automount-recovery.sh` não interfere no `sccache`.

### 3.4 Agente de Expurgo Preventivo (`scripts/sccache-prune.sh`) (#68, #83)
Executa diariamente às 04:00 via `roles/systemd/sccache-prune.service` e `roles/systemd/sccache-prune.timer` com prioridade mínima (`nice -n 19`, `ionice -c 3`) e log via `logger -t sccache-prune`:
- Atua em `SCCACHE_TARGET_DIR="${SCCACHE_TARGET_DIR:-/var/cache/sccache}"` (sem dependência de `HD2_MOUNT`).
- **Aging:** remove arquivos regulares com `-atime +30 -mtime +30`, preservando diretórios base (`0` a `f`, `preprocessor`).
- **Teto preventivo (cota de 20 GB):** `MAX_SIZE_KB=18874368` (18 GB) e `TARGET_SIZE_KB=15728640` (15 GB), removendo os arquivos mais antigos em lote até atingir o patamar alvo.
- **Sanitização:** remove travas (`*.lock`) e temporários (`*.tmp*`) com mais de 120 minutos.
- Verificação: `tests/infra/test_sccache_central_service.sh`, `tests/infra/test_forgejo_runner_cargo_cache.sh`, `tests/infra/test_sccache_prune.sh`.
