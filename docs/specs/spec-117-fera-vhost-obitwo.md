# Spec 117 — Vhost estático fera.2lp.in (Fera do Futebol)

## Decisão

Publicar o build Wasm do jogo Fera do Futebol em `https://fera.2lp.in`,
servido pelo Caddy de borda do obitwo como arquivos estáticos versionados
neste repo. Decisão da Lumen em 2026-12-11: infra própria em vez de
GitHub Pages ou download de HTML a cada playtest.

## Desenho

- Arquivos em `obitwo/stacks/infra/static/fera/`:
  `index.html`, `mq_js_bundle.js`, `macroquad-gamepads-0.1.js`,
  `fera-app.wasm` (gerados por `tools/build-web.sh` no repo do jogo).
- Compose do `caddy_edge` monta `./static/fera:/srv/fera:ro`.
- Caddyfile ganha vhost `fera.2lp.in` com `root * /srv/fera`,
  `file_server`, compressão e `Cache-Control: no-cache` para o playtest
  sempre pegar o build mais novo sem baixar arquivo.
- Wasm é servido como `application/wasm` pelo file_server do Caddy.

## Deploy

1. DNS: registro `fera` na zona `2lp.in` (Cloudflare) apontando para o
   obitwo, no mesmo padrão de `zotero.2lp.in`.
2. No obitwo: `git pull` deste repo e reiniciar o `caddy_edge`
   (`docker compose up -d` na stack infra) para montar o volume novo.
3. Builds seguintes: atualizar os arquivos em `static/fera/` via commit
   e repetir o pull; o Caddy serve o arquivo novo sem restart.

## Árvore de decisão para a Natasha

- Se o jogo crescer para assets grandes, migrar os binários para o
  Mocambo/R2 e manter só o vhost; não inchar este repo.
- Se um dia houver CI na Gambi publicando o build, o watcher substitui
  o commit manual dos arquivos; o vhost não muda.
