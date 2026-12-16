# Samba e Hook `inotify` WebP-to-JPG no `obizero`

Documento permanente consolidado a partir do ticket #102.

## 1. Contexto e Árvore de Decisões

O `obizero` expõe compartilhamentos Samba gerenciados pelo instalador canônico `obizero/install_obizero.sh` (`[mediacenter]` e `[toJPG]`), além de uma pasta compartilhada no HD2 (`/media/hd2/toJPG`) que converte automaticamente arquivos `.webp` gravados nela para `.jpg`, higieniza nomes com `detox` e resolve colisões com sufixo `_01`, `_02`, etc.

- **Gatilho `inotifywait -e close_write` sem `-r` (em vez de `create`/`modify` ou `incron`):**
  - Clientes Samba escrevem arquivos em blocos; `close_write` só dispara quando o descritor é fechado ao fim da transferência.
  - `incron` foi descartado por histórico de travamentos silenciosos do daemon.
  - Monitoramento restrito à raiz (`-r` omitido) reduz consumo de watches e isola a área temporária `.tmp/work/`.
- **Área intermediária `.tmp/work/` no mesmo filesystem (em vez de `/tmp` ou `detox -n`):**
  - `mv` dentro do mesmo filesystem é atômico (`rename(2)`), gerando `MOVED_FROM`/`MOVED_TO` e não `CLOSE_WRITE`, evitando reacionamento do gatilho.
  - Rodar `detox` dentro de `.tmp/work/` dispensa parsing frágil de `detox -n` e evita renomear arquivos ainda sendo gravados na raiz.
- **WebP animado reduzido ao 1º frame (`"$file[0]"` com `magick`, qualidade `90`):**
  - Alternativas `.mp4` e `.gif` foram descartadas porque os consumidores esperam apenas imagens estáticas `.jpg`.
- **Remoção de `[automedia]` e preservação de `[mediacenter]`:**
  - `[automedia]` apontava para o mesmo caminho de `[mediacenter]` com sintaxe quebrada e foi removido. Arquivos `.jpg` pré-existentes em `/media/hd2/toJPG` não são reprocessados na inicialização.

## 2. Contrato de Componentes

1. **Script canônico (`scripts/samba-webp-to-jpg.sh`):**
   - Monitora `WATCH_DIR` (padrão `/media/hd2/toJPG`) com `inotifywait -m -e close_write --format '%w%f'`.
   - Ignora diretórios, arquivos inexistentes e entradas ocultas (`.tmp`, etc.).
   - Para `.webp`/`.WEBP`: converte apenas o primeiro frame (`"$file[0]"`) com qualidade `90` para `$WATCH_DIR/.tmp/work/<base>.jpg`, aplica `detox`, resolve colisão na raiz (`_01`, `_02`...), move atomicamente para `$WATCH_DIR` e só então remove o `.webp` original.
   - Para demais arquivos (como `.jpg`): move para `$WATCH_DIR/.tmp/work/`, aplica `detox`, resolve colisão na raiz (`_01`, `_02`...) e move de volta para `$WATCH_DIR`.
2. **Unit systemd (`roles/systemd/samba-webp-to-jpg.service`):**
   - `User=lumen`, `Group=lumen`, `After=local-fs.target smbd.service media-hd2.mount`, `Restart=always`.
3. **Instalador (`obizero/install_obizero.sh`):**
   - Idempotente: instala `samba`, `inotify-tools`, `detox`, `imagemagick`.
   - Cria `/media/hd2/toJPG` com dono `lumen:lumen`.
   - Gera `/etc/samba/smb.conf` com `[mediacenter]` e `[toJPG]` (anônimo RW: `guest ok = yes`, `guest only = yes`, `writable = yes`, `force user = lumen`) sem `[automedia]`.
   - Instala `scripts/samba-webp-to-jpg.sh` em `/usr/local/bin/` e `roles/systemd/samba-webp-to-jpg.service` em `/etc/systemd/system/`, recarregando e habilitando `smbd` e `samba-webp-to-jpg.service`.

## 3. Verificação

- `tests/infra/test_samba_tojpg.sh` valida sintaxe, permissões, unit systemd, idempotência no instalador e comportamento hermético de conversão `.webp`, `detox` e colisões.
