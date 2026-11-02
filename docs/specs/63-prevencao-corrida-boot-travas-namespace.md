# Especificação Técnica — Ticket #63: Prevenção de Corrida no Boot e Travas de Namespace no Automount

## 1. Contexto & Problema
Durante a inicialização do host `obizero`, ocorreu uma condição de corrida entre a montagem primária via `/etc/fstab` e o evento `udev add` disparado pelo kernel, que aciona `hd-recovery@.service`.

O script `hd-automount-recovery.sh` executou `clean_mount_zombies` incondicionalmente, matando processos `ntfs-3g` via `pkill -9`. Ao mesmo tempo, o container `filebrowser` (com subida automática no Docker) possuía volume bind de `/home/lumen` (que continha symlink para `/media/hd1/Downloads`). Ao encerrar o FUSE com descritores abertos no container:
1. A partição entrou em estado `Transport endpoint is not connected` (`ENOTCONN`).
2. O dispositivo de bloco `/dev/sdb1` permaneceu travado com `EBUSY` (`Can't open blockdev: Device or resource busy`), impedindo a remontagem do NTFS.
3. Adicionalmente, o parser do `awk -F'||'` no `media-manager` falhava na divisão de campos devido à interpretação de `||` como alternância booleana na regex do awk.

---

## 2. Solução Arquitetural

### 2.1. Idempotência no `hd-automount-recovery.sh`
- Antes de parar stacks e limpar processos FUSE, testar se o disco já está montado e operando saudavelmente:
  ```bash
  if mountpoint -q "$MOUNT_POINT" && timeout 2 ls "$MOUNT_POINT" >/dev/null 2>&1; then
      logger -t "$LOG_TAG" "$MOUNT_POINT ja esta montado e operacional. Pulando desmontagem."
  else
      # Rotina defensiva de desmontagem e reparo
  ```
- Caso já esteja montado, apenas assegura a inicialização dos contêineres dependentes sem matar o driver FUSE.

### 2.2. Parada Defensiva do Filebrowser e Binds do Host
- No helper de parada defensiva do HD1, incluir a parada do `filebrowser`:
  ```bash
  FILEBROWSER_COMPOSE="/home/lumen/src/baquara-infra/obizero/stacks/filebrowser/compose.yml"
  [ -f "$FILEBROWSER_COMPOSE" ] && docker compose -f "$FILEBROWSER_COMPOSE" stop || true
  ```
- No final da subida de serviços dependentes, religar o `filebrowser` (`up -d --pull never`).

### 2.3. Correção do Parser no `media-manager` e `media-watchdog.sh`
- Utilizar delimitador regex seguro no awk: `awk -F'[|][|]'` para separar deterministicamente `Name`, `State` e `Status`.

---

## 3. Critérios de Aceite & DD-TDD
- [ ] Teste automatizado `tests/infra/test_media_manager_resilience.sh` atualizado para validar:
  - Idempotência de montagem sadia no `hd-automount-recovery.sh`.
  - Tratamento do `filebrowser` na rotina de desconexão/reconexão.
  - Correção na extração de campos `awk -F'[|][|]'` no `media-manager`.
- [ ] Testes herméticos e testes de mutação cobrindo regressões na checagem de montagem prévia.
