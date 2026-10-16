# Especificação Técnica: Restabelecimento e Alinhamento do Pipeline Arr no Obizero

- **Ticket**: [#18](https://github.com/lumenpink/baquara/issues/18)
- **Status**: Concluído / Validado
- **Data**: 2026-10-16
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O pipeline **Arr** (`radarr`, `sonarr`, `prowlarr`, `jellyseerr` e `flaresolverr`) é o núcleo de automação, indexação e solicitação de mídia do homelab Baquara no nó `obizero`.

O ticket [#18](https://github.com/lumenpink/baquara/issues/18) estabelece os seguintes requisitos:
1. **Auditoria e Estado dos Serviços**:
   - Diagnosticar o status e garantir que os containers `radarr` (filmes), `sonarr` (séries), `prowlarr` (indexadores), `jellyseerr` (gerenciador de pedidos) e `flaresolverr` (solucionador de desafios Cloudflare) estejam ativos e saudáveis.
2. **Isolamento de Rede e Comunicação Inter-Container**:
   - Todos os serviços do pipeline de automação devem compartilhar a rede interna `media_net`.
   - Garantir comunicação direta via DNS interno da rede Docker:
     - `radarr` -> `qbittorrent:8181` e `prowlarr:9696`
     - `sonarr` -> `qbittorrent:8181` e `prowlarr:9696`
     - `prowlarr` -> `flaresolverr:8191`
     - `jellyseerr` -> `radarr:7878` e `sonarr:8989`
3. **Resiliência de Armazenamento e Suporte a Hardlinks**:
   - `radarr` e `sonarr` devem ter montagem bind da raiz de dados `/media/hd1/mediacenter_data` apontando para `/data` com a diretiva `create_host_path: false`.
   - Isso garante suporte pleno a hardlinks sem duplicar espaço em disco ou I/O ao importar downloads do `qbittorrent` para a pasta de mídia.
4. **Roteamento e Autenticação no Proxy Reverso Caddy**:
   - Assegurar que os subdomínios `radarr.{$DOMAIN:lohn.in}`, `sonarr.{$DOMAIN:lohn.in}`, `prowlarr.{$DOMAIN:lohn.in}` e `seerr.{$DOMAIN:lohn.in}` estejam declarados no Caddyfile do `obizero`.
   - Rota `seerr`: restrita a `import vpn_only`.
   - Rotas `radarr`, `sonarr` e `prowlarr`: protegidas por `import vpn_only` e `import authelia_auth`.

---

## 2. Contrato Técnico da Stack

### 2.1 Docker Compose (`obizero/stacks/media/compose.yml`)
- **Serviço 1 (`radarr`)**:
  - Imagem: `lscr.io/linuxserver/radarr:latest`
  - Container name: `radarr`
  - Portas: `"7878:7878"`
  - Volumes:
    - `./config/radarr:/config`
    - Bind protegido: `source: /media/hd1/mediacenter_data`, `target: /data`, `create_host_path: false`
  - Redes: `media_net`

- **Serviço 2 (`sonarr`)**:
  - Imagem: `lscr.io/linuxserver/sonarr:latest`
  - Container name: `sonarr`
  - Portas: `"8989:8989"`
  - Volumes:
    - `./config/sonarr:/config`
    - Bind protegido: `source: /media/hd1/mediacenter_data`, `target: /data`, `create_host_path: false`
  - Redes: `media_net`

- **Serviço 3 (`prowlarr`)**:
  - Imagem: `lscr.io/linuxserver/prowlarr:latest`
  - Container name: `prowlarr`
  - Portas: `"9696:9696"`
  - Volumes:
    - `./config/prowlarr:/config`
  - Redes: `media_net`

- **Serviço 4 (`jellyseerr`)**:
  - Imagem: `ghcr.io/seerr-team/seerr:latest`
  - Container name: `jellyseerr`
  - Portas: `"5055:5055"`
  - Volumes:
    - `./config/jellyseerr:/app/config`
  - Redes: `media_net`

- **Serviço 5 (`flaresolverr`)**:
  - Imagem: `flaresolverr/flaresolverr:latest`
  - Container name: `flaresolverr`
  - Portas: `"8191:8191"`
  - Redes: `media_net`

### 2.2 Roteamento Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)
```caddy
seerr.{$DOMAIN:lohn.in} {
	import vpn_only
	reverse_proxy jellyseerr:5055
}

radarr.{$DOMAIN:lohn.in} {
	import vpn_only
	import authelia_auth
	reverse_proxy radarr:7878
}

sonarr.{$DOMAIN:lohn.in} {
	import vpn_only
	import authelia_auth
	reverse_proxy sonarr:8989
}

prowlarr.{$DOMAIN:lohn.in} {
	import vpn_only
	import authelia_auth
	reverse_proxy prowlarr:9696
}
```

---

## 3. Critérios de Verificação Automatizada (Testes)
- [x] O arquivo `obizero/stacks/media/compose.yml` deve declarar os 5 serviços: `radarr`, `sonarr`, `prowlarr`, `jellyseerr`, `flaresolverr`.
- [x] As portas expostas devem corresponder a `7878` (radarr), `8989` (sonarr), `9696` (prowlarr), `5055` (jellyseerr) e `8191` (flaresolverr).
- [x] Os binds de dados em `radarr` e `sonarr` devem usar a diretiva de proteção `create_host_path: false`.
- [x] Todos os 5 serviços devem estar vinculados à rede `media_net`.
- [x] As rotas reversas do Caddyfile devem estar declaradas para `seerr`, `radarr`, `sonarr` e `prowlarr` com suas devidas restrições de segurança (`vpn_only` e `authelia_auth`).
- [x] Validações sintáticas via `docker compose config` e `caddy adapt` devem passar com sucesso.
- [x] Testes de mutação rejeitando ausência de binds protegidos e falhas de autenticação SSO devem ser validados.
