# Especificação Técnica — Ticket #61: Stack do Mocambo Server no Obizero e Proxy Reverso no Obitwo

## 1. Contexto & Objetivos
O **Mocambo Server** é o cofre central de armazenamento, sincronização WebDAV, compatibilidade S3 e busca semântica do ecossistema. Ele deve ser implantado no homelab local **obizero** (onde residem os discos e o hardware local) e exposto para a internet através do proxy reverso de borda **obitwo** sob o subdomínio `mocambo-server.2lp.in`.

---

## 2. Componentes e Topologia

```mermaid
flowchart LR
    Client["Mocambo Client / App"] -->|HTTPS mocambo-server.2lp.in| Obitwo["obitwo (Caddy Proxy Reverso)"]
    Obitwo -->|VPN Tailscale 100.69.210.39:8080| Obizero["obizero (Docker Compose mocambo)"]
    Obizero --> Storage["Volumes /srv/mocambo (storage + db)"]
```

### 2.1. Stack Docker no Obizero (`obizero/stacks/mocambo/compose.yml`)
- **Serviço**: `mocambo`
- **Imagem**: `gambi.2lp.in/lumen/mocambo:latest`
- **Portas**: `"8080:8080"` exposta na malha
- **Volumes**:
  - `/srv/mocambo/storage:/data/storage`
  - `/srv/mocambo/data:/data`
- **Rede**: `public_net` (externa)
- **Healthcheck**: `wget -q --spider http://127.0.0.1:8080/health || exit 1`

### 2.2. Proxy Reverso no Obitwo (`obitwo/stacks/infra/static/caddy/Caddyfile`)
- Vhost: `mocambo-server.2lp.in`
- Compressão: `encode zstd gzip`
- Limite de corpo de requisição para uploads grandes de mídia: `max_size 500MB`
- Encaminhamento: `reverse_proxy {$OBIZERO_TAILSCALE_IP:100.69.210.39}:8080`

### 2.3. Resolução Split-Horizon no Obione (`obione/stacks/dns/static/dnsmasq.conf`)
- Registro: `host-record=mocambo-server.2lp.in,100.69.210.39,fd7a:115c:a1e0::b432:d227`

---

## 3. Critérios de Aceite & Verificação DD-TDD
- [ ] Teste automatizado `tests/infra/test_obizero_mocambo_stack.sh` validando a existência e conformidade dos manifestos no compose, caddyfile e dnsmasq.
- [ ] Testes de mutação verificando detecção de ausência do vhost ou da imagem.
- [ ] Execução com zero falhas no teste de integração da infraestrutura.
