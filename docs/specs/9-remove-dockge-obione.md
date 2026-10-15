# Especificação Técnica: Remoção do Serviço Dockge do Nó de Borda Obione

- **Ticket**: [#9](https://github.com/lumenpink/baquara/issues/9)
- **Status**: Concluído / Validado
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
No nó de borda `obione`, a stack de infraestrutura (`obione/stacks/infra/compose.yml`) continha o serviço `dockge` (porta 5001) para gerenciamento de containers e stacks Docker.

Com a consolidação e automação das esteiras de infraestrutura como código (IaC) e deploys controlados via git/CCCP, a interface web do Dockge no nó de borda tornou-se obsoleta e desnecessária. Sua manutenção expõe desnecessariamente o socket Docker (`/var/run/docker.sock`) a um container e consome memória/CPU em um nó VPS com recursos estritos.

Sua remoção mitiga riscos de segurança, reduz a superfície de ataque externa/VPN e simplifica a stack de borda para conter apenas o proxy reverso Caddy e serviços essenciais.

---

## 2. Contrato Técnico e Critérios de Limpeza

### 2.1 Alteração no Docker Compose (`obione/stacks/infra/compose.yml`)
- O arquivo deve conter exclusivamente o serviço `caddy_edge` e a rede externa `public_net`.
- O bloco `dockge:` com imagem `louislam/dockge:latest`, mapeamento do Docker socket `/var/run/docker.sock`, volumes de stacks e dados locais deve ser integralmente suprimido.
- A integridade do serviço `caddy_edge` (portas 80, 443 TCP/UDP, volumes e variáveis de ambiente) deve ser preservada.

### 2.2 Remoção da Rota no Caddyfile (`obione/stacks/infra/static/caddy/Caddyfile`)
- O bloco de roteamento reverso `dockge.{$DOMAIN:lohn.in}` que encaminhava requisições para `dockge:5001` deve ser removido.
- Os snippets globais (como `authelia_global`) e rotas essenciais remanescentes (como `mx.2lp.in`) devem ser preservados.

### 2.3 Ajuste no Split-Horizon DNS (`obione/stacks/dns/static/dnsmasq.conf`)
- A entrada `host-record=dockge.lohn.in,100.124.111.43,fd7a:115c:a1e0::a934:6f2c` apontando para o `obione` deve ser removida para evitar que clientes da VPN resolvam um serviço inexistente na porta 5001 daquele host.
- As demais entradas do `dnsmasq.conf` (wildcard `*.lohn.in`, `lumen.pink`, `obitwo`) permanecem intocadas.

### 2.4 Saneamento Operacional no Host de Produção `obione`
1. Parar e remover o container Dockge:
   ```bash
   docker stop dockge && docker rm dockge
   ```
2. Sincronizar os arquivos declarativos em `/home/ubuntu/stacks/infra/compose.yml` e `/home/ubuntu/stacks/infra/static/caddy/Caddyfile`.
3. Recarregar a configuração do Caddy em tempo de execução:
   ```bash
   docker exec caddy_edge caddy reload --config /etc/caddy/Caddyfile
   ```
4. Sincronizar `/home/ubuntu/stacks/dns/static/dnsmasq.conf` e reiniciar o container de DNS (`docker restart dns`).

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] Teste estático valida que `obione/stacks/infra/compose.yml` NÃO contém o serviço `dockge` nem referência a `louislam/dockge`.
- [ ] Teste estático valida que `obione/stacks/infra/static/caddy/Caddyfile` NÃO contém referências a `dockge:5001` nem bloco `dockge.{$DOMAIN:lohn.in}`.
- [ ] Teste estático valida que `obione/stacks/dns/static/dnsmasq.conf` NÃO contém `host-record=dockge.lohn.in`.
- [ ] Teste de integridade confirma que `caddy_edge` permanece configurado com portas 80 e 443 (TCP e UDP) no `compose.yml`.
