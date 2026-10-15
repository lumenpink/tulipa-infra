# Especificação Técnica: Página Genérica de Status para o Nó de Borda Obione

- **Ticket**: [#10](https://github.com/lumenpink/baquara/issues/10)
- **Status**: Concluído / Validado
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
O nó `obione` atua como nó de borda de rede para o cluster Baquara, desempenhando as funções de Edge DNS (dnsmasq), Mail Relay (Postfix) e Edge Reverse Proxy (Caddy). Após o descomissionamento do gerenciador Dockge (ticket #9), o nó não possui aplicações de usuário final hospedadas diretamente em sua raiz web.

Ao receber acessos HTTP/HTTPS diretos (seja pelo IP público, pela VPN ou por varreduras externas), o servidor deve responder com uma página informativa simples e minimalista confirmando que o sistema está operacional, sem fornecer quaisquer vetores de enumeração de serviços ou pistas sobre a arquitetura interna.

---

## 2. Princípio Fundamental: Proteção por Obscuridade Total (Zero Leakage)
A página e suas respostas HTTP **NÃO DEVEM** conter:
- Nomes de nós (`obione`, `obizero`, `obitwo`, etc.).
- Nomes de domínios internos ou do cluster (`baquara`, `lohn`, `lumen`, etc.).
- Identificação da stack de software ou serviços internos (`caddy`, `dnsmasq`, `postfix`, `dockge`, etc.).
- Endereços IP internos, faixas de Tailscale ou credenciais.
- Requisições a recursos de terceiros (sem CDNs, sem fontes externas, sem scripts analíticos).

O conteúdo visual deve ser estritamente genérico e minimalista, apresentando apenas um indicador neutro (ex.: `● System Operational`).

---

## 3. Contrato Técnico e Implementação

### 3.1 Arquivo Estático (`obione/stacks/infra/static/www/index.html`)
- Página HTML5 auto-contida com CSS inline e paleta escura (dark mode nativo).
- Responsiva para dispositivos móveis e desktop.
- Texto visual: Indicador de status ativo e a mensagem genérica `System Operational`.

### 3.2 Configuração do Compose (`obione/stacks/infra/compose.yml`)
- No serviço `caddy_edge`, adicionar a montagem em modo somente leitura:
  ```yaml
  - ./static/www:/usr/share/caddy:ro
  ```
- Manter a integridade das portas 80/443 e das variáveis de ambiente.

### 3.3 Configuração do Proxy Reverso (`obione/stacks/infra/static/caddy/Caddyfile`)
- Adicionar bloco de captura HTTP na porta 80 (`:80`):
  ```caddy
  :80 {
      root * /usr/share/caddy
      file_server

      header {
          -Server
          X-Content-Type-Options "nosniff"
          X-Frame-Options "DENY"
          Referrer-Policy "no-referrer"
          Permissions-Policy "interest-cohort=()"
          Content-Security-Policy "default-src 'none'; style-src 'unsafe-inline'"
      }
  }
  ```
- O cabeçalho padrão `Server: Caddy` deve ser suprimido com a diretiva `-Server`.
- O endpoint existente `mx.2lp.in` e os snippets globais permanecem intocados.

---

## 4. Critérios de Verificação Automatizada (Testes)
- [ ] O arquivo `obione/stacks/infra/static/www/index.html` deve existir e conter estrutura HTML válida.
- [ ] O arquivo HTML NÃO deve conter palavras sensíveis: `obione`, `obizero`, `obitwo`, `baquara`, `lohn`, `lumen`, `postfix`, `dnsmasq`, `dockge`.
- [ ] O arquivo `obione/stacks/infra/compose.yml` deve conter a montagem do volume estático em `/usr/share/caddy:ro`.
- [ ] O arquivo `obione/stacks/infra/static/caddy/Caddyfile` deve declarar `:80`, servir de `/usr/share/caddy`, suprimir `-Server` e configurar os cabeçalhos de segurança (CSP, X-Frame-Options, X-Content-Type-Options).
- [ ] A sintaxe da composição e do Caddyfile deve ser aprovada por `docker compose config` e `caddy validate`.
