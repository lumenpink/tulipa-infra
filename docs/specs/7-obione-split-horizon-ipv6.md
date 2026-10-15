# Especificação Técnica: Split-Horizon DNS com Wildcard e Suporte IPv6 no Obione

- **Ticket**: [#7](https://github.com/lumenpink/baquara/issues/7)
- **Status**: Proposto / Em Especificação
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
O nó de borda `obione` executa o container `dns` (`strm/dnsmasq`) que serve como resolvedor DNS Split-Horizon para clientes na VPN Tailscale (MagicDNS com rota de busca para `lohn.in`).

Dois problemas críticos de estabilidade foram identificados:
1. **Ausência de bind IPv6 da Tailscale**: O container expõe a porta 53 apenas no IPv4 `100.124.111.43:53`, recusando conexões no IPv6 da Tailscale (`fd7a:115c:a1e0::a934:6f2c:53`). Dispositivos com pilha dupla IPv4/IPv6 (ex: tablets Android) priorizam IPv6 para queries DNS, resultando em timeouts intermitentes e falhas de resolução.
2. **Ausência de regra Wildcard para serviços internos**: Serviços internos hospedados no `obizero` sob o domínio `*.lohn.in` (como `ai.lohn.in`, `git.lohn.in`, etc.) exigiam cadastro manual pontual no `dnsmasq.conf`. Qualquer subdomínio não listado vazava para os upstreams públicos (Cloudflare), onde o IP público não possui portas expostas.
3. **Loop de desafio TLS ACME no Caddy do `obione`**: O `Caddyfile` do `obione` declarava um bloco de fallback `*.lohn.in` com reverse proxy via VPN para o `obizero`, gerando erros `TLS alert internal error` pela tentativa impossível de emitir certificado wildcard via HTTP-01 sem desafio DNS-01.

---

## 2. Contrato Técnico e Invariantes

### 2.1 Bind Dual-Stack no Docker Compose (`obione/stacks/dns/compose.yml`)
- Portas expostas:
  - `${TAILSCALE_IP:-100.124.111.43}:53:53/udp`
  - `${TAILSCALE_IP:-100.124.111.43}:53:53/tcp`
  - `[fd7a:115c:a1e0::a934:6f2c]:53:53/udp`
  - `[fd7a:115c:a1e0::a934:6f2c]:53:53/tcp`

### 2.2 Resolução Wildcard e Precedência (`obione/stacks/dns/static/dnsmasq.conf`)
- Regra padrão Wildcard para serviços locais no `obizero`:
  ```ini
  address=/.lohn.in/100.69.210.39
  address=/.lohn.in/fd7a:115c:a1e0::b432:d227
  ```
- Precedência de Exceções Específicas:
  - `dockge.lohn.in` resolve estritamente para o `obione` (`100.124.111.43` / `fd7a:115c:a1e0::a934:6f2c`).
  - Domínios sob `lumen.pink` e `2lp.in` continuam mapeados para o `obitwo` (`100.90.43.39` / `fd7a:115c:a1e0::aa34:2b28`).
  - Upstreams públicos (`server=1.1.1.1`, `server=8.8.8.8`) atendem qualquer query fora de `lohn.in` ou exceções expressas.

### 2.3 Saneamento do Reverse Proxy no `obione` (`obione/stacks/infra/static/caddy/Caddyfile`)
- Remoção do bloco `*.{$DOMAIN:lohn.in}, {$DOMAIN:lohn.in}`.
- O `obione` atende exclusivamente a seu próprio serviço local (`dockge.{$DOMAIN:lohn.in}`), enquanto todo o tráfego de outros serviços sob `*.lohn.in` flui diretamente da VPN para o `obizero` com terminação TLS local.

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] Teste estático valida declaração dos binds IPv4 e IPv6 no compose do `dns`.
- [ ] Teste estático valida presença do wildcard `address=/.lohn.in/...` (IPv4 e IPv6).
- [ ] Teste estático valida precedência da exceção `dockge.lohn.in` apontando para o `obione`.
- [ ] Teste estático assegura ausência de bloco `*.lohn.in` no Caddyfile do `obione`.
