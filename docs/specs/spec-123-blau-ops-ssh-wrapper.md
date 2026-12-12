# Spec 123 — Acesso SSH limitado da Blau aos obis (`blau-ops`)

- **Ticket:** `#123` — `feat(ops): acesso SSH limitado da Blau aos obis (wrapper blau-ops)`

## 1. Contexto e Objetivo

Permitir que a agente Blau execute ações operacionais nos três nós (`obizero`, `obione`, `obitwo`) via SSH sobre Tailscale (`100.64.0.0/10`), sem shell interativo, sem pertencimento ao grupo `docker` e sem acesso irrestrito de `root`.

## 2. Arquitetura de Segurança (Duas Barreiras)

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

### 2.1 Níveis Operacionais

- **Nível 0 (Leitura):**
  - `status` (uptime, load, disco, memória)
  - `units` / `unit <nome>` (status systemd na allowlist)
  - `logs <unidade> [linhas]` (`journalctl -u <unidade> -n <linhas>`, max 500)
  - `containers` (`docker ps -a`)
  - `clogs <container> [linhas]` (`docker logs --tail <linhas> <container>`, max 500)
  - `ports` (`ss -tulpn`)
  - `stacks` / `stack <nome>` (`docker compose ps` na stack permitida)
  - `drift` (compara checkout do `tulipa-infra` com `stacks/` ignorando `.env`, `.env.example`, `data/`, `cache/`, `logs/`, reportando modificados e extras)

- **Nível 1 (Operação reversível):**
  - `restart <alvo>` / `reload <alvo>` para containers da allowlist (unidades systemd críticas como `docker` exigem Nível 2)
  - `sync` (`git pull --ff-only` no checkout somente se estiver na branch `main` e com árvore limpa; no `obione` e `obitwo`, copia arquivos rastreados de `<node>/stacks/` para `/home/ubuntu/stacks/` preservando `.env` e volumes, e alerta se houver arquivos extras não-ignorados no destino)
  - `stack-update <nome>` (para stacks não-críticas: `docker compose pull` + `up -d --remove-orphans`, registrando digest antes/depois e `ps`; stacks críticas exigem Nível 2)

- **Nível 2 (Mudança — exige `--approved` explícito):**
  - `restart docker --approved` / `reload docker --approved`
  - `stack-update <critica> --approved` (stacks críticas: `infra`, `dns`, `mail`, `mail-relay`, `auth`)
  - `apt-update --approved` (`apt-get update`)
  - `apt-install <pacote> --approved` (`DEBIAN_FRONTEND=noninteractive apt-get install -y <pacote>`, nome estrito `^[a-z0-9][a-z0-9.+_-]{0,63}$`)
  - `prune --approved` (`docker image prune -f`)
  - `reboot --approved` (`systemctl reboot`)

**Fora da allowlist sempre:** shell livre, edição de arquivos no host, escrita em `/etc`, `systemctl enable/disable/mask`, remoção de pacotes, `docker compose down -v`, `ssh`/`tailscaled` (se caírem, derrubam o acesso remoto).

## 3. Topologia por Host (`shared/blau-ops/hosts/*.conf`)

- **`obizero`:** usuário de stacks `lumen`, checkout `/home/lumen/src/tulipa-infra`, stacks `/home/lumen/stacks`, stacks críticas `infra,auth,mail`.
- **`obione`:** usuário de stacks `ubuntu`, checkout `/home/ubuntu/tulipa-infra`, stacks `/home/ubuntu/stacks`, stacks críticas `dns,infra,mail-relay`.
- **`obitwo`:** usuário de stacks `ubuntu`, checkout `/home/ubuntu/tulipa-infra`, stacks `/home/ubuntu/stacks`, stacks críticas `infra`.

## 4. Árvore de Decisão para a Natasha

- **Por que `ssh` e `tailscaled` ficam fora da allowlist?**
  Um `restart` remoto nesses dois serviços derruba o próprio túnel/canal de administração em caso de falha de configuração.
- **Por que `sync` exige `main` limpa no `obizero`?**
  `/home/lumen/src/tulipa-infra` é o checkout de trabalho da Lumen; rodar `git pull --ff-only` durante uma branch `feat/*` quebraria ou sujaria o trabalho local.
- **Por que `sync` no `obione`/`obitwo` só copia arquivos rastreados e alerta sobre extras?**
  Evita apagar `.env` e volumes locais, mas também evita deixar silenciosamente artefatos obsoletos (como `compose.yml` antigo após migração para `compose.yaml`) sem avisar.
- **Por que gerar `/etc/sudoers.d/blau-ops` a partir do mesmo `host.conf`?**
  Garante que o wrapper e o `sudoers` nunca divirjam e elimina curingas (`*`) no `sudoers`.
- **Limitação explícita da flag `--approved`:**
  Ela previne disparos acidentais e deixa a intenção registrada no log de auditoria, mas não impede uma agente que já conhece a flag; aprovação criptográfica/OTP de uso único fica para uma fase 2 se necessária.
