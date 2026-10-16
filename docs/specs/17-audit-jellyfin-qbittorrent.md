# Especificação Técnica: Auditoria e Restabelecimento do Jellyfin e qBittorrent

- **Ticket**: [#17](https://github.com/lumenpink/baquara/issues/17)
- **Status**: Concluído / Validado
- **Data**: 2026-10-16
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O **Jellyfin** (servidor de mídia e streaming pessoal) e o **qBittorrent** (cliente de torrent com interface web) são componentes essenciais do pipeline de mídia do homelab hospedados no nó central `obizero`.

O ticket [#17](https://github.com/lumenpink/baquara/issues/17) estabelece os seguintes requisitos de auditoria e conformidade:
1. **Auditoria de Armazenamento e Permissões Físicas**:
   - Garantir a integridade das montagens do disco externo `/media/hd1` sob o ponto de montagem `/media/hd1/mediacenter_data`.
   - Validar permissões de usuário e grupo `1000:1000` (`lumen:lumen`) em todas as pastas do repositório de dados (`media/`, `torrents/`, `incomplete/`).
2. **Resiliência a Desconexão de Discos Externos (`create_host_path: false`)**:
   - Validar que as montagens do tipo bind nos serviços `jellyfin` e `qbittorrent` declarem estritamente `create_host_path: false`, evitando que a engine Docker crie pastas órfãs na raiz do sistema operacional caso o HD externo seja desconectado.
3. **Roteamento Seguro no Proxy Reverso Caddy**:
   - Assegurar que os subdomínios `jellyfin.{$DOMAIN:lohn.in}` e `torrents.{$DOMAIN:lohn.in}` estejam declarados no Caddyfile do `obizero`.
   - `jellyfin` deve conter `import vpn_only` para restringir acesso à VPN Tailscale.
   - `torrents` deve conter `import vpn_only` e `import authelia_auth` para autenticação de dois fatores e SSO via Authelia.
4. **Isolamento de Estado e Higiene no Repositório**:
   - Criação de `obizero/stacks/media/.gitignore` para impedir que arquivos de configuração voláteis gerados pelos containers (`./config/`) ou caches locais sejam versionados no Git.
   - Criação de `obizero/stacks/media/.env.example` documentando portas e parâmetros do ecossistema de mídia.

---

## 2. Contrato Técnico da Stack

### 2.1 Docker Compose (`obizero/stacks/media/compose.yml`)
- **Serviço 1 (`jellyfin`)**:
  - Imagem: `lscr.io/linuxserver/jellyfin:latest`
  - Container name: `jellyfin`
  - Portas: `"8096:8096"`
  - Devices: `/dev/dri/renderD128`, `/dev/dri/card0`
  - Group add: `"992"` (render/video)
  - Volumes:
    - `./config/jellyfin:/config`
    - Bind protegido: `source: /media/hd1/mediacenter_data/media`, `target: /data/media`, `create_host_path: false`
  - Redes: `media_net`
- **Serviço 2 (`qbittorrent`)**:
  - Imagem: `lscr.io/linuxserver/qbittorrent:latest`
  - Container name: `qbittorrent`
  - Portas: `"8181:8181"`, `"6881:6881"`, `"6881:6881/udp"`
  - Volumes:
    - `./config/qbittorrent:/config`
    - Bind protegido: `source: /media/hd1/mediacenter_data`, `target: /data`, `create_host_path: false`
  - Redes: `media_net`

### 2.2 Roteamento Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)
```caddy
jellyfin.{$DOMAIN:lohn.in} {
	import vpn_only
	reverse_proxy jellyfin:8096
}

torrents.{$DOMAIN:lohn.in} {
	import vpn_only
	import authelia_auth
	reverse_proxy qbittorrent:8181
}
```

### 2.3 Arquivos de Apoio
- `obizero/stacks/media/.gitignore`:
  ```gitignore
  config/
  data/
  .env
  ```
- `obizero/stacks/media/.env.example`:
  Documentando `PUID`, `PGID`, `TZ` e portas padrões.

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] O arquivo `obizero/stacks/media/compose.yml` deve existir e declarar os serviços `jellyfin` e `qbittorrent`.
- [ ] O serviço `jellyfin` deve utilizar a imagem `lscr.io/linuxserver/jellyfin:latest`, expor a porta 8096 e configurar bind com `create_host_path: false`.
- [ ] O serviço `qbittorrent` deve utilizar a imagem `lscr.io/linuxserver/qbittorrent:latest`, expor a porta 8181 e configurar bind com `create_host_path: false`.
- [ ] O arquivo `obizero/stacks/media/.gitignore` deve existir e ignorar `config/` e `.env`.
- [ ] O arquivo `obizero/stacks/media/.env.example` deve existir e conter as variáveis recomendadas.
- [ ] O Caddyfile do `obizero` deve conter os blocos `jellyfin.{$DOMAIN:lohn.in}` (com `import vpn_only`) e `torrents.{$DOMAIN:lohn.in}` (com `import vpn_only` e `import authelia_auth`).
- [ ] Validações sintáticas via `docker compose config` e `caddy adapt` devem passar com sucesso.
