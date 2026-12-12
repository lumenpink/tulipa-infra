# Spec 121 — Watcher de publicação contínua do Fera do Futebol no obitwo

- **Ticket:** `#121` — `feat(fera): watcher no obitwo publica build do jogo a cada push`
- **Substitui:** `#119` (sync manual de binários Wasm no `tulipa-infra`)
- **Complementa:** [spec-117-fera-vhost-obitwo.md](spec-117-fera-vhost-obitwo.md)

## 1. Contexto e Problema

Na spec `#117`, o vhost `https://fera.2lp.in` foi configurado no `caddy_edge` do `obitwo` servindo arquivos estáticos versionados em `obitwo/stacks/infra/static/fera/`. No `#119`, cada novo build do jogo exigia copiar os artefatos (`index.html`, `fera-app.wasm`, `mq_js_bundle.js`, `macroquad-gamepads-0.1.js`) manualmente para o `tulipa-infra`, commitar e dar `git pull` no `obitwo`.

Esse fluxo acopla o ciclo de build do jogo (`lumen/fera-do-futebol`) ao repositório de infraestrutura (`tulipa-infra`) e incha o histórico Git da infra com binários `.wasm` a cada iteração.

## 2. Desenho da Solução

```text
+-----------------------------------+
| gambi.2lp.in/lumen/fera-do-futebol|
| branch: web (dist/* versionado)   |
+-----------------+-----------------+
                  | git fetch --depth 1 (a cada 60s)
                  v
+-----------------------------------+
| obitwo/stacks/infra               |
|                                   |
|  +-----------------------------+  |
|  | fera_watcher (1000:1000)    |  |
|  | - /repo  <- ./data/fera-repo|  |
|  | - /srv/fera <- ./data/fera  |  |
|  +--------------+--------------+  |
|                 | escrita atomica via .staging/
|                 v                 |
|  ./data/fera (gitignored)         |
|                 | bind mount (:ro)|
|                 v                 |
|  +-----------------------------+  |
|  | caddy_edge                  |  |
|  | root * /srv/fera            |  |
|  | https://fera.2lp.in         |  |
|  +-----------------------------+  |
+-----------------------------------+
```

### 2.1 Componentes

1. **Serviço `fera_watcher` em `obitwo/stacks/infra/compose.yml`**
   - Imagem construída localmente via `./fera-watcher/Dockerfile` (`alpine:3.20` + `git`, rodando em POSIX `sh`).
   - Executa sem privilégios com `user: "${APP_UID:-1000}:${APP_GID:-1000}"` e `restart: unless-stopped`.
   - Monta dois diretórios persistentes ignorados pelo Git (`**/data/` no `.gitignore`):
     - `./data/fera-repo:/repo`: clone raso persistente da branch `web` para evitar re-clonar o histórico completo a cada ciclo/reinício.
     - `./data/fera:/srv/fera`: diretório de publicação compartilhado com o `caddy_edge`.
   - Variáveis de ambiente configuráveis com defaults seguros:
     - `FERA_REPO_URL`: `https://gambi.2lp.in/lumen/fera-do-futebol.git` (repositório público; sem necessidade de token).
     - `FERA_REPO_BRANCH`: `web`.
     - `FERA_DIST_SUBDIR`: `dist`.
     - `FERA_CHECK_INTERVAL`: `60` (segundos entre verificações).

2. **Serviço `caddy_edge` em `obitwo/stacks/infra/compose.yml`**
   - Passa a montar `./data/fera:/srv/fera:ro` no lugar de `./static/fera:/srv/fera:ro`.
   - O `Caddyfile` não muda (`root * /srv/fera`, `file_server`, `Cache-Control: no-cache`).
   - Os binários anteriormente versionados em `obitwo/stacks/infra/static/fera/` são removidos do repositório.

3. **Algoritmo de Sincronização (`obitwo/stacks/infra/fera-watcher/entrypoint.sh`)**
   - Suporta o modo `--once` (executa um único ciclo e retorna o código de saída) para testes determinísticos, além do loop daemon padrão.
   - **Inicialização:** se `/repo/.git` não existir (ou estiver corrompido), executa `git clone --depth 1 --branch "$REPO_BRANCH" "$REPO_URL" /repo` e publica o conteúdo de `/repo/$DIST_SUBDIR`.
   - **Verificação incremental:** executa `git fetch --depth 1 origin "$REPO_BRANCH"` e compara `git rev-parse HEAD` com `git rev-parse FETCH_HEAD`. Se os SHAs forem iguais e `/srv/fera/index.html` já existir e não estiver vazio, não toca nos arquivos publicados.
   - **Atualização atômica:** quando há commit novo (ou publicação inicial):
     1. Valida que `/repo/$DIST_SUBDIR/index.html` existe e não está vazio antes de alterar `/srv/fera`.
     2. Copia os arquivos de `/repo/$DIST_SUBDIR` para `/srv/fera/.staging` (mesmo sistema de arquivos de `/srv/fera`).
     3. Move primeiro os assets (`.wasm`, `.js`, etc.) e por último o `index.html` de `.staging/` para `/srv/fera/` via `mv` (operação `rename(2)` atômica no mesmo filesystem, evitando que o Caddy sirva `index.html` novo com `.wasm` antigo ou arquivo truncado).
     4. Remove arquivos obsoletos em `/srv/fera` que não existem mais em `/repo/$DIST_SUBDIR` (preservando apenas diretórios ocultos de controle se houver).
   - **Resiliência e Healthcheck (GOST 7.1):**
     - Erros transitórios de rede no `git fetch` são registrados em log e não derrubam o container; o loop tenta novamente após `CHECK_INTERVAL`.
     - A cada ciclo bem-sucedido (atualizado ou já em dia), atualiza `/tmp/watcher.heartbeat`.
     - O `healthcheck` do container valida simultaneamente que `/tmp/watcher.heartbeat` foi atualizado nos últimos 5 minutos e que `/srv/fera/index.html` existe e não está vazio (`test -s`).

## 3. Árvore de Decisão para a Natasha

- **Por que `./data/fera` (Opção A) em vez de sobrescrever `./static/fera`?**
  `static/fera` era rastreado pelo Git em `tulipa-infra`. Se o watcher escrevesse diretamente dentro da árvore rastreada no `obitwo`, o próximo `git pull` do `tulipa-infra` falharia por conflito local. Usar `./data/fera` (já coberto por `**/data/` no `.gitignore`) separa código de infraestrutura de artefatos de runtime.
- **Por que adicionar `fera_watcher` em `obitwo/stacks/infra/compose.yml` em vez de criar uma stack nova?**
  `caddy_edge` já vive em `obitwo/stacks/infra/compose.yml` (que é referenciado por múltiplos testes existentes de infraestrutura e pelo `obitwo/install_obitwo.sh`). Manter ambos no mesmo `compose.yml` garante que o volume `./data/fera` seja compartilhado no mesmo ciclo de deploy sem acoplamento entre stacks distintas.
- **Por que container em loop em vez de `cron` / `systemd timer` no host?**
  A seção 7.3 do `.gost/GOST.md` proíbe explicitamente daemons ou serviços rodando diretamente no sistema operacional hospedeiro dos servidores.
- **Por que polling via `git fetch` em vez de webhook da Gambi?**
  Mantém o `obitwo` sem superfície nova de webhook exposta só para deploy estático, seguindo o modelo pull-only de `obitwo/stacks/blog/watcher`. Se no futuro for necessário deploy sub-segundo, basta expor um trigger que invoque `/entrypoint.sh --once` sem alterar o armazenamento em `./data/fera`.
- **Por que criar `./data/fera` e `./data/fera-repo` antes de subir o container?**
  Se o diretório do bind mount não existir no host, o daemon do Docker o cria como `root:root`, causando `Permission denied` no container que roda como `1000:1000`. O `obitwo/install_obitwo.sh` e o runbook abaixo garantem a criação prévia com o usuário dono do deploy.

## 4. Deploy e Operação no `obitwo`

1. No `obitwo`, dentro do checkout de `tulipa-infra`:
   ```sh
   git pull
   mkdir -p obitwo/stacks/infra/data/fera obitwo/stacks/infra/data/fera-repo
   cd obitwo/stacks/infra
   docker compose up -d --build
   ```
2. Verificar saúde:
   ```sh
   docker compose ps
   docker compose logs --tail 30 fera_watcher
   curl -fsS -I https://fera.2lp.in/index.html
   ```
3. **Rollback:** caso um build quebrado entre na branch `web`, reverter o commit na branch `web` de `lumen/fera-do-futebol` (o watcher aplicará o commit revertido em até 60s).
