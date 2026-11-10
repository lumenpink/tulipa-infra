# Especificação Técnica — Renomear Forge Primária para gambi.2lp.in (#33)

## 1. Contexto e Motivação
A forja independente do ecossistema GOST adota oficialmente a identidade e domínio canônico **`gambi.2lp.in`** (abreviação identitária de Gambiarra / Gambi).
Conforme determinação explícita de governança e saneamento de infraestrutura, o domínio legado `git.2lp.in` **NÃO** deve ser mantido como alias. Todo tráfego deve falhar imediatamente se tentar acessar o nome legado, expondo dependências residuais no ecossistema de desenvolvimento.

## 2. Requisitos de Infraestrutura e Rede

### 2.1 Borda e Proxies Reversos (Caddy)
1. **Edge VPS (`obione`):**
   - Arquivo: `obione/stacks/infra/static/caddy/Caddyfile`
   - O bloco de proxy reverso da forja deve ser estritamente:
     ```caddy
     gambi.2lp.in {
         reverse_proxy {$OBIZERO_TAILSCALE_IP:100.69.210.39}:3000
     }
     ```
   - O domínio `git.2lp.in` deve ser expressamente removido.
2. **Servidor Host (`obizero`):**
   - Arquivo: `obizero/stacks/infra/static/caddy/Caddyfile`
   - O bloco de proxy reverso interno para `forgejo:3000` deve responder estritamente sob `gambi.2lp.in`:
     ```caddy
     gambi.2lp.in {
         reverse_proxy forgejo:3000
     }
     ```
   - Não conter referências a `git.2lp.in` ou `git.lumen.pink`.

### 2.2 Resolução DNS Interna Split-Horizon (`dnsmasq`)
1. **Configuração (`obione/stacks/dns/static/dnsmasq.conf`):**
   - Conter o registro canônico:
     ```
     host-record=gambi.2lp.in,100.69.210.39,fd7a:115c:a1e0::b432:d227
     ```
   - Não conter registros para `git.2lp.in`.

### 2.3 Runner do Forgejo
1. **Configuração Modelo (`obizero/stacks/forgejo-runner/config.yaml.example`):**
   - Apontar `url: https://gambi.2lp.in`.

## 3. Critérios de Aceite e Verificação
1. Os testes automatizados em `tests/infra/test_obizero_forgejo_stack.sh` e `tests/dns/test_obione_dns.sh` devem auditar a presença obrigatória de `gambi.2lp.in` e rejeitar formalmente `git.2lp.in`.
2. Testes de mutação devem certificar que a presença acidental de `git.2lp.in` ou a ausência de `gambi.2lp.in` reprova a esteira.
