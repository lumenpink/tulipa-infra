# Especificação Técnica: Modularização e Versionamento da Stack Lacraia

- **Ticket**: [#14](https://github.com/lumenpink/baquara/issues/14)
- **Status**: Concluído / Validado
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
A aplicação Lacraia (player e scrobbler musical minimalista) encontra-se em operação estável no nó homelab `obizero`, porém sua composição Docker Compose e arquivos de configuração não estavam formalmente versionados no repositório de infraestrutura como código `baquara-infra`.

Esta especificação estabelece os seguintes requisitos:
1. **Versionamento Declarativo no Repositório**: Criação de `obizero/stacks/lacraia/compose.yml` refletindo as variáveis de ambiente, portas, volumes e labels de atualização automática via Watchtower.
2. **Integração de Rede com o Proxy Reverso**: Conexão do container à rede externa `public_net` para permitir comunicação interna direta com o Caddy por nome de container.
3. **Roteamento Seguro com Proteção VPN**: Disponibilização do subdomínio `lacraia.{$DOMAIN:lohn.in}` no Caddyfile do `obizero`, restrito a acessos internos ou autenticados via Tailscale VPN (`import vpn_only`).
4. **Isolamento de Dados de Estado**: Declaração explícita de `.gitignore` para impedir o versionamento acidental das pastas de dados (`./data`) e cache (`./cache`), além de um arquivo `.env.example` documentando as variáveis e chaves de integração externas (Last.fm).

---

## 2. Contrato Técnico da Stack

### 2.1 Docker Compose (`obizero/stacks/lacraia/compose.yml`)
- **Serviço**: `lacraia`
- **Imagem**: `lumenpink/lacraia:latest`
- **Container Name**: `lacraia`
- **Restart Policy**: `unless-stopped`
- **Portas**:
  - `"2011:2011"`
- **Volumes**:
  - `./data:/app/data`
  - `./cache:/app/cache`
  - `/etc/localtime:/etc/localtime:ro`
- **Ambiente**:
  - `PORT=2011`
  - `HOST=0.0.0.0`
  - `LACRAIA_MASTER_KEY=${LACRAIA_MASTER_KEY:-2011}`
  - `LASTFM_API_KEY=${LASTFM_API_KEY:-da2da4f74b847952244990b26ee6808c}`
  - `LASTFM_SHARED_SECRET=${LASTFM_SHARED_SECRET:-fbe68aaafe4e830391a6c62ad4a914c6}`
  - `LACRAIA_DB_PATH=/app/data/lacraia.sqlite`
  - `LACRAIA_CACHE_DIR=/app/cache`
  - `LACRAIA_SITE_DIR=/app/site`
- **Redes**:
  - `public_net` (external: true)
- **Labels**:
  - `"com.centurylinklabs.watchtower.enable=true"`

### 2.2 Roteamento no Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)
- Bloco para a Lacraia sob o domínio base com proteção VPN:
  ```caddy
  # Lacraia Music Player / Scrobbler
  lacraia.{$DOMAIN:lohn.in} {
      import vpn_only
      reverse_proxy lacraia:2011
  }
  ```

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] O arquivo `obizero/stacks/lacraia/compose.yml` deve existir e declarar o serviço `lacraia`.
- [ ] A imagem oficial `lumenpink/lacraia:latest` deve estar configurada.
- [ ] A porta `2011:2011` e os volumes `./data:/app/data`, `./cache:/app/cache` devem estar presentes.
- [ ] A rede `public_net` deve estar declarada como externa.
- [ ] O arquivo `obizero/stacks/infra/static/caddy/Caddyfile` deve conter o bloco `lacraia.{$DOMAIN:lohn.in}` com `import vpn_only` e `reverse_proxy lacraia:2011`.
- [ ] O arquivo `obizero/stacks/lacraia/.gitignore` deve ignorar `data/`, `cache/` e `.env`.
- [ ] Validações sintáticas via `docker compose config` e `caddy adapt` devem passar com sucesso.
