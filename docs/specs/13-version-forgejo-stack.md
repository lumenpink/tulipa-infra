# Especificação Técnica: Modularização, Versionamento e Borda do Forgejo Git Server

- **Ticket**: [#13](https://github.com/lumenpink/baquara/issues/13)
- **Status**: Concluído / Validado
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
O servidor Forgejo (anteriormente operante em um nó Orange Pi) foi recuperado e colocado em operação preliminar no host `obizero`. O container encontra-se ativo em produção, porém sua composição Compose não estava formalmente versionada no repositório `baquara-infra`.

Além do versionamento estrito da stack, esta especificação estabelece os seguintes requisitos fundamentais:
1. **Domínio Canônico Unificado**: Adoção de `git.2lp.in` como domínio primário do ecossistema, mantendo `git.lumen.pink` e `git.lohn.in` como aliases transparentes de compatibilidade.
2. **Resiliência a Armazenamento Externo (`create_host_path: false`)**: Como os dados do Forgejo residem em partição de HD externo (`/media/hd2/forgejo`), a composição do Compose deve impedir a criação indevida de diretórios fantasmas no disco raiz do sistema operacional caso o HD não esteja montado no momento da inicialização.
3. **Acesso Público pela Internet via Nó de Borda (`obione`)**: Acesso HTTP/HTTPS público roteado através do Caddy Edge no `obione` via túnel seguro Tailscale para o `obizero`.
4. **SSH Git Passthrough na Porta 22 Padrão**: Habilitar a clonagem e push via `git@git.2lp.in:repo.git` diretamente na porta 22 (sem necessidade de porta alternativa 2222), interceptando o usuário `git` no OpenSSH tanto no `obizero` quanto no `obione`.

---

## 2. Contrato Técnico da Stack

### 2.1 Docker Compose (`obizero/stacks/forgejo/compose.yml`)
- **Serviço**: `forgejo`
- **Imagem**: `code.forgejo.org/forgejo/forgejo:10.0.1`
- **Container Name**: `forgejo`
- **Restart Policy**: `unless-stopped`
- **Ambiente**:
  - `USER_UID=1000`
  - `USER_GID=1000`
  - `FORGEJO__log__LEVEL=Warn` (suprime logs `[I]` rotineiros de `[router] completed ... 200 OK`, preservando avisos `[W]` como `router: slow` e erros `[E]`; Ticket #110)
- **Rotação de Logs Docker (`#110`)**:
  - Driver `json-file` com `max-size: "50m"` e `max-file: "3"` (teto de 150 MB), evitando crescimento irrestrito do JSON log no disco raiz (`/`).
  - **Alternativas descartadas:** (a) *Driver `none`* — descartada por inviabilizar diagnóstico rápido via `docker logs`; (b) *`FORGEJO__log__LEVEL=Error`* — descartada por ocultar avisos `[W]` de latência (`router: slow`).
- **Redes**:
  - `internal_net` (external: true)
  - `public_net` (external: true)
- **Portas**:
  - `"3030:3000"` (HTTP local e depuração)
  - `"2222:22"` (SSH nativo do container)
- **Volumes com `create_host_path: false`**:
  ```yaml
  volumes:
    - type: bind
      source: /media/hd2/forgejo
      target: /mnt/hd/forgejo
      bind:
        create_host_path: false
    - type: bind
      source: /media/hd2/forgejo/custom
      target: /data/gitea
      bind:
        create_host_path: false
    - /etc/timezone:/etc/timezone:ro
    - /etc/localtime:/etc/localtime:ro
  ```

### 2.2 Roteamento no Caddy do Obizero (`obizero/stacks/infra/static/caddy/Caddyfile`)
- Rota para o Forgejo sem bloqueio `vpn_only`, permitindo conexões oriundas do nó de borda e do homelab:
  ```caddy
  git.2lp.in, git.lumen.pink, git.{$DOMAIN:lohn.in} {
      reverse_proxy forgejo:3000
  }
  ```

### 2.3 Roteamento de Borda no Caddy do Obione (`obione/stacks/infra/static/caddy/Caddyfile`)
- Captura pública de `git.2lp.in` na VPS de borda com terminação TLS e encaminhamento seguro pelo túnel Tailscale:
  ```caddy
  git.2lp.in {
      reverse_proxy {$OBIZERO_TAILSCALE_IP:100.69.210.39}:3000
  }
  ```

### 2.4 Resolução Split-Horizon DNS (`obione/stacks/dns/static/dnsmasq.conf`)
- Registros explícitos para resolução interna dentro da VPN Tailscale:
  ```conf
  host-record=git.2lp.in,100.69.210.39,fd7a:115c:a1e0::b432:d227
  host-record=git.lumen.pink,100.69.210.39,fd7a:115c:a1e0::b432:d227
  ```

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] O arquivo `obizero/stacks/forgejo/compose.yml` deve existir e declarar o serviço `forgejo`.
- [ ] A diretiva `bind.create_host_path: false` deve estar configurada estritamente para os mounts `/media/hd2/forgejo`.
- [ ] As redes `internal_net` e `public_net` devem ser declaradas como externas.
- [ ] A rota `git.2lp.in` deve constar no Caddyfile do `obizero` sem `import vpn_only`.
- [ ] A rota `git.2lp.in` deve constar no Caddyfile do `obione` com `reverse_proxy` para o IP Tailscale do `obizero`.
- [ ] O split-horizon DNS deve conter `git.2lp.in` apontando para o IP do `obizero`.
- [ ] Validações sintáticas via `docker compose config` e `caddy validate` devem passar com sucesso.
