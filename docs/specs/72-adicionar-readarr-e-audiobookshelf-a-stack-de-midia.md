# Especificação Técnica: Integração de Readarr e Audiobookshelf na Stack de Mídia

- **Ticket**: [#72](https://gambi.2lp.in/lumen/baquara-infra/issues/72)
- **Status**: Concluído / Validado
- **Data**: 2026-11-10
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

A stack de mídia do homelab Baquara no nó `obizero` atende vídeos (Jellyfin/Radarr/Sonarr/Bazarr) e mangás/quadrinhos (Komga/Suwayomi). Para estender o suporte nativo a audiolivros, podcasts e livros digitais, integraremos duas soluções consolidadas:

1. **Readarr**: Gerenciador de downloads, busca, organização e monitoramento automatizado de livros e audiobooks, integrado aos indexadores via Prowlarr e cliente torrent via qBittorrent.
2. **Audiobookshelf**: Servidor auto-hospedado dedicado à biblioteca de audiolivros e podcasts, com interface web responsiva, suporte a streaming com transcoder sob demanda, controle individual de progresso por usuário e aplicativos móveis nativos (iOS e Android) via Tailscale VPN.

---

## 2. Contrato Técnico da Stack

### 2.1 Docker Compose (`obizero/stacks/media/compose.yml`)

#### Serviço 1: `readarr`
- **Imagem**: `lscr.io/linuxserver/readarr:develop`
- **Container Name**: `readarr`
- **Portas**: `"8788:8787"`
  - *Nota*: A porta host 8787 está alocada pelo RStudio Server (`rserver`). Mapeamos 8788 no host para 8787 no container. Internamente no Caddy (`media_net`), o acesso é direto à porta 8787.
- **Ambiente**:
  - `PUID=1000`
  - `PGID=1000`
  - `TZ=America/Sao_Paulo`
- **Volumes**:
  - `./config/readarr:/config`
  - Bind protegido para a raiz de mídia:
    ```yaml
    - type: bind
      source: /media/hd1/mediacenter_data
      target: /data
      bind:
        create_host_path: false
    ```
- **Redes**: `media_net`
- **Reinício**: `unless-stopped`

#### Serviço 2: `audiobookshelf`
- **Imagem**: `ghcr.io/advplyr/audiobookshelf:latest`
- **Container Name**: `audiobookshelf`
- **Portas**: `"13378:80"`
- **Usuário**: `"1000:1000"`
- **Ambiente**:
  - `TZ=America/Sao_Paulo`
- **Volumes**:
  - `./config/audiobookshelf/config:/config`
  - `./config/audiobookshelf/metadata:/metadata`
  - Binds protegidos para acervo:
    ```yaml
    - type: bind
      source: /media/hd1/mediacenter_data/media/audiobooks
      target: /audiobooks
      bind:
        create_host_path: false
    - type: bind
      source: /media/hd1/mediacenter_data/media/podcasts
      target: /podcasts
      bind:
        create_host_path: false
    ```
- **Redes**: `media_net`
- **Reinício**: `unless-stopped`

---

### 2.2 Proxy Reverso Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)

```caddy
# Gerenciamento de Livros e Audiolivros (Readarr)
readarr.{$DOMAIN:lohn.in} {
	import vpn_only
	import authelia_auth
	reverse_proxy readarr:8787
}

# Servidor e Streaming de Audiolivros e Podcasts (Audiobookshelf)
audiobooks.{$DOMAIN:lohn.in}, audiobookshelf.{$DOMAIN:lohn.in} {
	import vpn_only
	reverse_proxy audiobookshelf:80
}
```

*Nota sobre autenticação:*
- `readarr`: Protegido por `authelia_auth` e `vpn_only`, alinhado às demais ferramentas administrativas (*arr).
- `audiobookshelf`: Protegido por `vpn_only` com autenticação própria da aplicação, possibilitando o pareamento contínuo dos aplicativos móveis oficiais em iOS e Android via Tailscale.

---

### 2.3 Dashboard de Mídia (`obizero/stacks/media/static/caddy/www/index.html`)

Inclusão de dois novos cards no grid:
1. **Readarr**:
   - URL: `https://readarr.lohn.in` (`data-sub="readarr"`)
   - Ícone: 📚
   - Cor de destaque: `#a3e635`
   - Descrição: "Gerenciamento, monitoramento e download automatizado de livros e audiolivros."
2. **Audiobookshelf**:
   - URL: `https://audiobooks.lohn.in` (`data-sub="audiobooks"`)
   - Ícone: 🎧
   - Cor de destaque: `#f59e0b`
   - Descrição: "Servidor e player de audiolivros e podcasts com streaming e sincronização mobile."

---

### 2.4 Monitoramento e Gestão (`scripts/media-manager`)

Inclusão de `readarr` e `audiobookshelf` na lista `media_services` do script de diagnóstico.

---

## 3. Critérios de Aceite e Testes (DD-TDD)

- [x] Declaração de `readarr` e `audiobookshelf` em `obizero/stacks/media/compose.yml`.
- [x] Binds protegidos com `create_host_path: false` para evitar criação espúria em caso de desconexão de HD.
- [x] Rotas `readarr.{$DOMAIN:lohn.in}` e `audiobooks.{$DOMAIN:lohn.in}` declaradas no Caddyfile com as proteções devidas.
- [x] Cards de Readarr e Audiobookshelf presentes e dinâmicos no dashboard estático.
- [x] Testes automatizados cobrindo os novos componentes em `tests/media/test_arr_pipeline.sh`.
- [x] Replicação funcional e subida no nó `obizero`.
