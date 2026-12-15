# Spec #143: Vhost `blau.2lp.in` no Caddy de borda do `obitwo` (tenant do Trama)

- **Ticket:** #143
- **Branch:** `feat/143-deploy-blau-2lp-in-dominio-apontando-para-o-obione-tenant-do-trama-sem-server-novo`

## Contexto e Correção de Host
O ticket `#143` mencionava inicialmente o `obione`, mas o processo do Trama do condomínio (multi-tenant por domínio, ADR-007 de `lumen/trama`) roda no **`obitwo`** (`obitwo/stacks/trama/compose.yaml`, vhost `trama.2lp.in` em `obitwo/stacks/infra/static/caddy/Caddyfile`, introduzido no `#130`).

`blau.2lp.in` é apenas um tenant desse mesmo processo (`tenants/blau.2lp.in/` gerenciado pela CLI do Trama), atendido pelo container `trama` na porta interna `3000` da rede Docker `public_net` — sem stack nova, sem contêiner novo e sem porta nova.

## Decisões e Alternativas Descartadas
1. **Host do proxy reverso (`obitwo` vs. `obione`):**
   - **Escolhido:** Declarar o vhost `blau.2lp.in` em `obitwo/stacks/infra/static/caddy/Caddyfile`, onde o container `trama` já compartilha a rede `public_net` com o `caddy_edge`.
   - **Descartado:** Terminar TLS no `obione` e fazer proxy via Tailscale para o `obitwo`, pois exigiria publicar a porta `3000` do Trama na interface Tailscale do `obitwo`, contrariando o requisito de nenhuma porta nova e adicionando um salto de rede desnecessário.
2. **Bloco separado no Caddyfile (`blau.2lp.in { ... }` vs. `trama.2lp.in, blau.2lp.in { ... }`):**
   - **Escolhido:** Adicionar um bloco separado `blau.2lp.in` com `encode zstd gzip` e `reverse_proxy trama:3000`. O Caddy preserva o cabeçalho `Host` original (`blau.2lp.in`) por padrão, permitindo o roteamento por tenant no Trama.
   - **Descartado:** Agrupar `trama.2lp.in, blau.2lp.in {` na mesma linha, pois quebraria a verificação `^trama.2lp.in {` em `tests/infra/test_obitwo_trama_stack.sh` e acoplaria certificados e ajustes futuros dos dois domínios.
3. **DNS público vs. split-horizon (`obione/stacks/dns/static/dnsmasq.conf`):**
   - **Escolhido:** Não alterar `dnsmasq.conf`. Domínios `2lp.in` deste serviço resolvem exclusivamente pela internet (DNS público externo apontando para o `obitwo`), seguindo o padrão de `trama.2lp.in` e `fera.2lp.in`.
   - **Descartado:** Inserir `host-record` local em `dnsmasq.conf`.

## Runbook de Deploy (Pré-requisitos Externos)
1. **Pré-requisitos no `lumen/trama`:** Multi-tenant (`lumen/trama#51`–`#54`) deployado no `obitwo` e tenant `blau.2lp.in` criado pela CLI de tenants (com senha de bootstrap entregue via cofre seguro).
2. **DNS público (fora deste repo):** Apontar `blau.2lp.in` para o `obitwo` (mesmo alvo de `trama.2lp.in`).
3. **Atualização no `obitwo`:** Sincronizar este repositório (`git pull`) e recarregar o `caddy_edge` na stack `obitwo/stacks/infra`.

## Critérios de Aceitação
- `obitwo/stacks/infra/static/caddy/Caddyfile` declara `blau.2lp.in` fazendo `reverse_proxy trama:3000`.
- Nenhuma stack, serviço, contêiner ou porta nova criada em `obitwo/stacks/` (incluindo `obitwo/stacks/trama/compose.yaml` inalterado).
- `obione/stacks/dns/static/dnsmasq.conf` permanece inalterado.
- `tests/infra/test_obitwo_blau_vhost.sh` e `tests/infra/test_obitwo_trama_stack.sh` passam integralmente.
