# Especificação Técnica: Reconciliação e Consolidação do Joaju no Obizero

- **Ticket**: [#16](https://github.com/lumenpink/baquara/issues/16) (e [#15](https://github.com/lumenpink/baquara/issues/15))
- **Status**: Concluído / Validado
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O serviço **Joaju** (orquestrador de diagramas acadêmicos e gráficos científicos com Typst, Kroki e R) estava sendo executado concorrentemente em dois nós:
1. No **`obitwo`** (VPS / nó de borda): concebido originalmente para demonstração pública, porém revelou-se com desempenho inadequado para cargas analíticas e de renderização gráfica pesada.
2. No **`obizero`** (servidor local de alta capacidade): onde os containers `joaju`, `kroki_gateway` e `kroki_mermaid` já operavam localmente, porém de forma avulsa a partir do repositório de desenvolvimento em `/home/lumen/src/joaju`, sem modularização ou rastreabilidade no repositório de infraestrutura `baquara-infra`.

Adicionalmente, os renderizadores **Kroki** (`kroki_gateway` e `kroki_mermaid`) constituem o backend gráfico e dependência direta do Joaju, unificando a resolução dos tickets [#15](https://github.com/lumenpink/baquara/issues/15) e [#16](https://github.com/lumenpink/baquara/issues/16).

Esta especificação define:
1. **Descomissionamento do Joaju no `obitwo`**: remoção da stack Docker declarativa e da rota no Caddy da borda, preservando os diretórios de dados locais para integridade da stack dependente **Tatupeba**.
2. **Modularização e Versionamento do Joaju no `obizero`**: criação da composição oficial contendo o compilador Joaju, o gateway Kroki e o renderer Mermaid companion, integrando à rede `public_net`.
3. **Roteamento Seguro com VPN**: exposição interna de `joaju.{$DOMAIN:lohn.in}` no Caddy do `obizero` restrita a acessos pela Tailscale (`import vpn_only`).
4. **Alinhamento do DNS Split-Horizon no `obione`**: atualização do registro `joaju.lumen.pink` apontando para o IP do `obizero` (`100.69.210.39`).

---

## 2. Contrato Técnico da Infraestrutura

### 2.1 Descomissionamento no `obitwo`
- Remoção do arquivo `obitwo/stacks/joaju/compose.yml`.
- Remoção do bloco de rota `{$JOAJU_DOMAIN:joaju.lohn.in}` em `obitwo/stacks/infra/static/caddy/Caddyfile`.
- Remoção das referências da variável `JOAJU_DOMAIN` em `obitwo/stacks/infra/compose.yml` e `obitwo/stacks/infra/.env.example`.
- Preservação da pasta local de dados em disco no host para o volume `../joaju/data:/data/joaju` consumido pelo container `tatupeba`.

### 2.2 Stack Oficial no Obizero (`obizero/stacks/joaju/compose.yml`)
- **Serviço 1 (`joaju`)**:
  - Imagem: `lumenpink/joaju:latest`
  - Container name: `joaju`
  - Restart: `unless-stopped`
  - Portas: `"3000:3000"`
  - Volumes: `./data:/data`
  - Ambiente:
    - `PORT=3000`
    - `KROKI_HOST=http://kroki_gateway:8000`
  - Redes: `joaju_net`, `public_net`
  - Depends on: `kroki`
- **Serviço 2 (`kroki`)**:
  - Imagem: `yuzutech/kroki:0.32.1`
  - Container name: `kroki_gateway`
  - Restart: `unless-stopped`
  - Ambiente:
    - `KROKI_MERMAID_HOST=kroki-mermaid`
    - `KROKI_MERMAID_PORT=8002`
  - Redes: `joaju_net`
  - Depends on: `kroki-mermaid`
- **Serviço 3 (`kroki-mermaid`)**:
  - Imagem: `yuzutech/kroki-mermaid:0.32.1`
  - Container name: `kroki_mermaid`
  - Restart: `unless-stopped`
  - Redes: `joaju_net`
- **Redes**:
  - `joaju_net`: driver bridge
  - `public_net`: external true

### 2.3 Roteamento no Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)
```caddy
# Joaju Academic Compiler & Diagram Renderer
joaju.{$DOMAIN:lohn.in} {
    import vpn_only
    reverse_proxy joaju:3000
}
```

### 2.4 Resolução DNS (`obione/stacks/dns/static/dnsmasq.conf`)
- Registro atualizado:
  ```dnsmasq
  host-record=joaju.lumen.pink,100.69.210.39,fd7a:115c:a1e0::b067:d227
  ```

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] `obitwo/stacks/joaju/compose.yml` deve estar ausente do repositório.
- [ ] `obitwo/stacks/infra/static/caddy/Caddyfile` não deve conter blocos `joaju:3000`.
- [ ] `obizero/stacks/joaju/compose.yml` deve existir e declarar os 3 serviços (`joaju`, `kroki`, `kroki-mermaid`).
- [ ] O serviço `joaju` deve depender do `kroki`, mapear porta 3000 e conectar às redes `joaju_net` e `public_net`.
- [ ] O serviço `kroki` deve apontar `KROKI_MERMAID_HOST=kroki-mermaid` e depender de `kroki-mermaid`.
- [ ] `obizero/stacks/infra/static/caddy/Caddyfile` deve conter o bloco `joaju.{$DOMAIN:lohn.in}` com `import vpn_only` e `reverse_proxy joaju:3000`.
- [ ] `obione/stacks/dns/static/dnsmasq.conf` deve mapear `joaju.lumen.pink` para o IP do `obizero` (`100.69.210.39`).
- [ ] Validações sintáticas via `docker compose config`, `caddy adapt`, `caddy validate` e `dnsmasq` devem passar com sucesso.
