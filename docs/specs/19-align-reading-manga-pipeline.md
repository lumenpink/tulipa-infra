# Especificação Técnica: Restabelecimento do Pipeline de Leitura e Mangás no Obizero

- **Ticket**: [#19](https://github.com/lumenpink/baquara/issues/19)
- **Status**: Concluído / Validado
- **Data**: 2026-10-16
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O pipeline de leitura e quadrinhos/mangás do homelab Baquara no nó `obizero` é composto por dois serviços integrados:
1. **Komga**: Servidor de mídia dedicado à leitura e organização de Histórias em Quadrinhos (HQs), mangás e e-books.
2. **Suwayomi-Server (Tachidesk)**: Servidor de download, rastreamento e indexação de mangás que consome extensões do ecossistema Tachiyomi e se integra ao Flaresolverr para transpor proteções anti-bot/Cloudflare.

O ticket [#19](https://github.com/lumenpink/baquara/issues/19) estabelece os seguintes requisitos:
1. **Auditoria de Armazenamento e Binds**:
   - Garantir a integridade das montagens do disco externo `/media/hd1` sob `/media/hd1/mediacenter_data/media/manga`.
   - Validar a aplicação estrita da proteção `create_host_path: false` nas montagens de bind de `komga` e `suwayomi`.
   - Assegurar permissões `1000:1000` (`lumen:lumen`) nas pastas de configuração locais (`./config/komga` e `./config/suwayomi`).
2. **Isolamento de Rede e Integração Inter-Container**:
   - Manter ambos os serviços na rede Docker `media_net`.
   - Garantir que o `suwayomi` consiga comunicar diretamente com `http://flaresolverr:8191`.
3. **Roteamento Seguro no Proxy Reverso Caddy**:
   - Subdomínio `manga.{$DOMAIN:lohn.in}` apontando para `komga:25600` com `import vpn_only` e `import authelia_auth`.
   - Subdomínios `mangarr.{$DOMAIN:lohn.in}` e `suwayomi.{$DOMAIN:lohn.in}` apontando para `suwayomi:4567` com `import vpn_only` e `import authelia_auth`.

---

## 2. Contrato Técnico da Stack

### 2.1 Docker Compose (`obizero/stacks/media/compose.yml`)
- **Serviço 1 (`komga`)**:
  - Imagem: `gotson/komga:latest`
  - Container name: `komga`
  - Portas: `"25600:25600"`
  - Volumes:
    - `./config/komga:/config`
    - Bind protegido: `source: /media/hd1/mediacenter_data/media/manga`, `target: /data`, `create_host_path: false`
  - Redes: `media_net`

- **Serviço 2 (`suwayomi`)**:
  - Imagem: `ghcr.io/suwayomi/suwayomi-server:preview`
  - Container name: `suwayomi`
  - Portas: `"4567:4567"`
  - Variáveis de ambiente:
    - `FLARESOLVERR_ENABLED=true`
    - `FLARESOLVERR_URL=http://flaresolverr:8191`
  - Volumes:
    - `./config/suwayomi:/home/suwayomi/.local/share/Tachidesk`
    - Bind protegido: `source: /media/hd1/mediacenter_data/media/manga`, `target: /manga`, `create_host_path: false`
  - Redes: `media_net`

### 2.2 Roteamento Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)
```caddy
# Servidor de Mangás (Komga)
manga.{$DOMAIN:lohn.in} {
	import vpn_only
	import authelia_auth
	reverse_proxy komga:25600
}

# Download e Monitoramento de Mangás (Mangarr / Suwayomi-Server)
mangarr.{$DOMAIN:lohn.in}, suwayomi.{$DOMAIN:lohn.in} {
	import vpn_only
	import authelia_auth
	reverse_proxy suwayomi:4567
}
```

---

## 3. Critérios de Verificação Automatizada (Testes)
- [x] O arquivo `obizero/stacks/media/compose.yml` deve declarar os serviços `komga` e `suwayomi`.
- [x] O serviço `komga` deve expor a porta `25600`, usar bind protegido com `create_host_path: false` e integrar à rede `media_net`.
- [x] O serviço `suwayomi` deve expor a porta `4567`, usar bind protegido com `create_host_path: false`, declarar integração com Flaresolverr e pertencer à rede `media_net`.
- [x] As pastas de configuração `./config/komga` e `./config/suwayomi` devem ter integridade de permissões.
- [x] O Caddyfile do `obizero` deve declarar rotas para `manga.{$DOMAIN:lohn.in}` e `mangarr.{$DOMAIN:lohn.in}, suwayomi.{$DOMAIN:lohn.in}` com proteção dupla (`vpn_only` e `authelia_auth`).
- [x] Validações sintáticas via `docker compose config` e `caddy adapt` devem passar com sucesso.
- [x] Testes de mutação rejeitando falta de autenticação Authelia ou falta de binds protegidos devem ser validados.
