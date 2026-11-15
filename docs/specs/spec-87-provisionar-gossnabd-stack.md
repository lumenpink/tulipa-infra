# Especificação Técnica — Ticket #87
# Provisionamento da Stack Gossnab Daemon (`gossnabd`) e Rota Reversa Caddy em `obizero`

- **Ticket:** #87
- **Tipo:** `feat(stacks)`
- **Escopo:** Provisionamento do serviço de abastecimento central (`gossnabd`) na infraestrutura homelab sob o nó `obizero`.

---

## 1. Contexto e Motivação

O ecossistema GOST e o Maestro CCCP consomem dinamicamente o catálogo e a esteira de orquestração do Gossnab. Para que o serviço opere em regime contínuo, resiliente e acessível via HTTPS na rede da plataforma, o daemon `gossnabd` deve ser implantado como uma stack Docker no nó de infraestrutura `obizero` e exposto através do reverse proxy Caddy sob o domínio `gossnab.{$DOMAIN:lohn.in}` com certificados ACME automáticos.

---

## 2. Desenho Arquitetural da Stack

```text
                  Internet / Tailscale VPN
                            │
                            ▼
              ┌───────────────────────────┐
              │     Caddy Reverse Proxy   │ (Stack infra em obizero)
              │ (obizero/stacks/infra/...)│
              └─────────────┬─────────────┘
                            │
               Rede Docker: public_net
                            │
                            ▼
              ┌───────────────────────────┐
              │    gossnabd (Port 8080)   │ (Stack gossnab em obizero)
              │ image: .../gossnab:latest │
              ├───────────────────────────┤
              │ • Healthcheck /healthz    │
              │ • Volume ./data:/app/data │
              │ • Usuário não-root 1000   │
              └───────────────────────────┘
```

### 2.1 Manifesto da Stack: `obizero/stacks/gossnab/compose.yaml`
- Arquivo em conformidade com a regra LILYA-006 (extensão estrita `.yaml`).
- Imagem: `gambi.2lp.in/lumen/gossnab:latest`.
- Nome do container e serviço: `gossnabd`.
- Conectado à rede externa `public_net`.
- Volume de persistência local: `./data:/app/data`.
- Healthcheck ativo no endpoint `/healthz`.

### 2.2 Rota Reversa no Caddyfile: `obizero/stacks/infra/static/caddy/Caddyfile`
- Subdomínio: `gossnab.{$DOMAIN:lohn.in}`.
- Roteamento: `reverse_proxy gossnabd:8080`.
- Certificado TLS automático gerado via Cloudflare DNS challenge.

---

## 3. Árvore de Decisões e Alternativas Descartadas (Para a Natasha)

- **Alternativa Descartada 1: Expor porta 8080 diretamente no host do obizero sem passar pelo Caddy.**
  - *Motivo do Descarte:* Causa conflito imediato com o container `mocambo` que já escuta em `0.0.0.0:8080` no host, além de privar o serviço de terminação TLS/HTTPS canônica e cabeçalhos de segurança padronizados.
- **Alternativa Descartada 2: Embutir a rota do gossnabd dentro da stack de mock/mocambo.**
  - *Motivo do Descarte:* Viola a segregação de responsabilidades de serviços. O Gossnab é um componente de governança autônomo e deve ter seu próprio ciclo de vida e diretório de dados isolado.
- **Alternativa Descartada 3: Hardcodar URLs privadas no cliente CLI em vez de requerer configuração.**
  - *Motivo do Descarte:* Fere o princípio constitucional de Fail-Fast (Seção 2.3 do GOST). Se não houver servidor configurado no cliente, este deve falhar explicitamente e nunca tentar fallbacks ocultos ou acoplados à infraestrutura interna.

---

## 4. Critérios de Aceite e Matriz de Testes

1. `test_gossnab_compose_manifest_exists`:
   - Verifica existência do arquivo `obizero/stacks/gossnab/compose.yaml`.
2. `test_gossnab_compose_conformance`:
   - Valida que o compose declara `public_net`, imagem `gambi.2lp.in/lumen/gossnab:latest`, porta interna 8080 e healthcheck `/healthz`.
3. `test_caddyfile_contains_gossnab_route`:
   - Valida que `obizero/stacks/infra/static/caddy/Caddyfile` contém o bloco `gossnab.{$DOMAIN:lohn.in}` com proxy para `gossnabd:8080`.

---

## 5. Resultados do Quality Gate (Fase 8)
- `tests/infra/test_obizero_gossnab_stack.sh`: Aprovado (todos os critérios e mutações validados).
- `docker compose config`: Aprovado (sintaxe, redes e volumes em conformidade).

