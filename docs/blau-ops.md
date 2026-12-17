# Contrato de Acesso SSH Limitado `blau-ops` nos Obis

Documento permanente consolidado a partir dos tickets #123, #146 e #149.

---

## 1. Arquitetura de Segurança em Três Barreiras (#123)

Permite que a agente Blau execute ações operacionais nos três nós (`obizero`, `obione`, `obitwo`) via SSH sobre Tailscale (`100.64.0.0/10`), sem shell interativo, sem pertencimento ao grupo `docker` e sem acesso irrestrito de `root`.

```text
ssh blau@<obi> "<comando>"
  |
  v
[Barreira 1: authorized_keys]
  restrict,from="100.64.0.0/10",command="/usr/local/bin/blau-ops" ssh-ed25519 ... blau
  |
  v
[Barreira 2: /usr/local/bin/blau-ops (root:root 0755)]
  - Rejeita metacaracteres de shell (; | & $ ` > < ( ) { } \n \r ' ")
  - Parseia tokens e valida contra /etc/blau-ops/host.conf
  - Exige --approved nos comandos de Nível 2
  - Registra tudo em logger (journal) + /var/log/blau-ops.log
  |
  v
[Barreira 3: /etc/sudoers.d/blau-ops (gerado de host.conf, zero curingas)]
  - Comandos NOPASSWD: explícitos por binário e alvo nomeado
```

### 1.1 Níveis Operacionais
- **Nível 0 (Leitura):** `status`, `units`, `unit <nome>`, `logs <unidade> [linhas]` (max 500), `containers`, `clogs <container> [linhas]` (max 500), `ports`, `stacks`, `stack <nome>`, `drift`.
- **Nível 1 (Operação reversível):** `restart <alvo>` / `reload <alvo>` (exceto unidades críticas), `sync` (`git pull --ff-only` somente em `main` limpa no `obizero`; cópia de arquivos rastreados preservando `.env` e volumes no `obione`/`obitwo`), `stack-update <nome>` (stacks não-críticas).
- **Nível 2 (Mudança — exige `--approved`):** `restart docker --approved`, `reload docker --approved`, `stack-update <critica> --approved`, `apt-update --approved`, `apt-install <pacote> --approved` (`^[a-z0-9][a-z0-9.+_-]{0,63}$`), `prune --approved`, `reboot --approved`.
- **Fora da allowlist sempre:** shell livre, edição de arquivos no host, escrita em `/etc`, `systemctl enable/disable/mask`, remoção de pacotes, `docker compose down -v`, `ssh`/`tailscaled`.

### 1.2 Topologia por Host (`shared/blau-ops/hosts/*.conf`)
- **`obizero`:** usuário de stacks `lumen`, checkout `/home/lumen/src/tulipa-infra`, stacks `/home/lumen/stacks`, stacks críticas `infra,auth,mail`.
- **`obione`:** usuário de stacks `ubuntu`, checkout `/home/ubuntu/tulipa-infra`, stacks `/home/ubuntu/stacks`, stacks críticas `dns,infra,mail-relay`.
- **`obitwo`:** usuário de stacks `ubuntu`, checkout `/home/ubuntu/tulipa-infra`, stacks `/home/ubuntu/stacks`, stacks críticas `infra`.

### 1.3 Árvore de Decisão
- **`ssh` e `tailscaled` fora da allowlist:** um `restart` remoto nesses dois serviços derrubaria o próprio canal de administração.
- **`sync` exige `main` limpa no `obizero`:** evita que `git pull --ff-only` quebre trabalho local em branch `feat/*`.
- **Sudoers gerado a partir de `host.conf`:** elimina divergência entre wrapper e `sudoers` e proíbe curingas (`*`).
- **Limitação da flag `--approved`:** previne disparos acidentais e registra intenção em log, sem substituir aprovação criptográfica/OTP caso seja necessária no futuro.

---

## 2. Exceção Controlada de Despacho da AGY no `obizero` (#146, #149)

### 2.1 Contrato de Execução no `obizero`
- **Binário:** `/home/lumen/.local/bin/agy` (dono `lumen:lumen`), executando sob conta `lumen`.
- **Invocação não interativa:** `/home/lumen/.local/bin/agy --mode auto --print-timeout 1800s --print="$PROMPT" </dev/null` (`--print=...` anexado com `=` para não consumir a flag seguinte).
- **Subcomandos `agy-*` no `obizero`:**
  - `agy-run [<repo>#]<ticket> <--approved|--labeled>` — despacha execução (ou enfileira se já houver execução ativa). A forma `agy-run <ticket>` é atalho para `tulipa-infra#<ticket>`.
  - `agy-status` — exibe o estado atual em formato `chave=valor`.
  - `agy-log <id>` — consulta a transcrição de um despacho em `/var/log/blau-ops/agy-<id>.log`.
  - `agy-cancel <id>` — cancela exclusivamente um despacho aguardando na fila (Nível 1), registrando `[AGY-CANCEL]` em `/var/log/blau-ops.log`. Não afeta o despacho em execução.
  - `agy-stop` — encerra o despacho em execução.

### 2.2 Decisões e Isolamento
1. **Launcher único (`/usr/local/bin/blau-agy-launch <repo>#<ticket> <--approved|--labeled>`) + controle (`/usr/local/sbin/blau-agy-ctl`):**
   - O wrapper e o launcher validam a sintaxe e o mapa fechado de repositórios em `/etc/blau-ops/agy-repos.conf` (`0644 root:root`, formato `repo=/caminho/do/checkout`).
   - Mapa inicial: `tulipa-infra` (`/home/lumen/src/tulipa-infra`), `trama` (`/home/lumen/src/trama`), `lauda` (`/home/lumen/src/lauda`) e `gossnab` (`/home/lumen/src/gossnab`). Repositórios fora do mapa são recusados; o diretório de trabalho do despacho é o checkout correspondente no mapa e o prompt mantém template fixo substituindo apenas `lumen/<repo>` e `#<N>`.
   - `status`, `log <id>`, `cancel <id>` e `stop` ficam isolados em `/usr/local/sbin/blau-agy-ctl` (logs em `0640 root:root`, controle de grupo via `/run/blau-ops/agy.pgid`).
2. **Modos mutuamente exclusivos (`--approved` vs `--labeled`):**
   - Todo despacho exige exatamente um dos dois modos, recusando ausência de modo ou ambos juntos.
   - `--approved`: aprovação explícita pela Lumen por despacho.
   - `--labeled`: pré-aprovação para tickets verificados pela Blau na API da Gambi carregando o selo `agy-ok`, restrita a tickets de leitura/diagnóstico e documentação (implementação e deploy seguem em `--approved`). O launcher registra `mode=labeled`, `repo`, `ticket` e `verified_at` (instante UTC) no log da transcrição e em `/var/log/blau-ops.log`.
3. **Desacoplamento em segundo plano (`setsid`) com lock `flock`, fila FIFO e timeout de 30 minutos:**
   - Adquire lock exclusivo (`flock -n /run/blau-ops/agy.lock`), lança worker via `setsid` liberando a sessão SSH e executa `timeout -k 15 1800 runuser -u lumen -- env -i HOME=/home/lumen USER=lumen LOGNAME=lumen PATH=...`.
   - **Fila FIFO (máximo 3 aguardando):** quando `agy.lock` está ocupado, novos despachos válidos entram em `/run/blau-ops/agy.queue` (espelhado em `/var/log/blau-ops/agy-queue.persist`) sob `agy-queue.lock`, retornando `queued=yes`, `position=` e `dispatch_id=` reservado; um 4º item aguardando é recusado. O worker drena a fila em ordem FIFO sob `agy.lock`, mantendo timeout de 30 min e transcrição separada por despacho.
   - **Queda ou reinício no meio da fila:** se não houver worker ativo (`running=no`) com pendências remanescentes em `agy.queue` ou `agy-queue.persist`, `agy-status` reporta `queue_state=interrupted` e `queue=0` (com `interrupted_queue=<n>`) sem retomar nada automaticamente.
4. **Blindagem de caminhos sob `root`:**
   - Quando `id -u == 0`, caminhos de estado, log, kill switch, mapa de repositórios e binário `agy` são constantes imutáveis; overrides `BLAU_AGY_*` só funcionam em execução não-root para testes unitários.
5. **Escopo restrito ao `obizero`, kill switch e `agy-status` estável:**
   - `blau-ops.sh`, `render-sudoers.sh` e `provision-blau-ops.sh` habilitam `agy-*` exclusivamente quando `NODE_NAME=obizero`. Em `obione` e `obitwo`, todos os subcomandos `agy-*` são recusados e o sudoers não contém `blau-agy-launch` nem `blau-agy-ctl`.
   - A presença de `/etc/blau-ops/agy.disabled` bloqueia `agy-run` imediatamente, impede o avanço da fila e aparece em `agy-status`.
   - `agy-status` emite `chave=valor` com `queue_state=`, `queue=`, `queued_id=`, `queued_repo=`, `queued_ticket=`, `queued_mode=` (quando há fila ativa) e `last_repo=`, `last_mode=` no último despacho.

### 2.3 Verificação
- `tests/infra/test_blau_ops_wrapper.sh`, `tests/infra/test_blau_ops_agy.sh` e `visudo -c`.
