# Especificação Técnica: Implantação da Stack Micro-Relay Lacraia no obione

- **Ticket**: [#60](https://gambi.2lp.in/lumen/baquara-infra/issues/60)
- **Status**: Em Implementação
- **Data**: 2026-11-01
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
A aplicação de áudio e jukebox móvel `lacraia` opera em veículos sob conexões celulares 5G e redes CGNAT sem IP público. Para viabilizar a conexão de passageiros como controle remoto via navegador sem que qualquer áudio atravesse a nuvem, a arquitetura adota um micro-relay WebSocket ultraleve (< 15 MB de memória e 0% de CPU em repouso).

O nó de borda `obione` hospeda os serviços de borda e possui IP público acessível. Esta especificação formaliza:
1. **Stack Declarativa no obione**: Criação de `obione/stacks/relay/compose.yml` declarando o serviço `lacraia_relay` a partir da imagem do registro da Gambi (`gambi.2lp.in/lumen/lacraia:latest`), executando `lacraia-core relay --port 8090`.
2. **Integração de Rede**: Conexão à rede `public_net` externa do Docker no `obione`.
3. **Healthcheck e Recuperação**: Verificação de integridade periódica em `http://localhost:8090/relay/health`.
4. **Proxy Reverso no Caddy de Borda**: Configuração do vhost `lacraia-relay.2lp.in` em `obione/stacks/infra/static/caddy/Caddyfile` apontando diretamente para `lacraia_relay:8090`.

---

## 2. Contrato Técnico

### 2.1 Docker Compose (`obione/stacks/relay/compose.yml`)
- **Serviço**: `lacraia_relay`
- **Imagem**: `gambi.2lp.in/lumen/lacraia:latest`
- **Container Name**: `lacraia_relay`
- **Restart**: `unless-stopped`
- **Command**: `["relay", "--port", "8090"]`
- **Portas**: `"8090:8090"`
- **Redes**: `public_net` (external: true)
- **Healthcheck**: `curl -f http://localhost:8090/relay/health`

### 2.2 Roteamento Reverso no Caddy (`obione/stacks/infra/static/caddy/Caddyfile`)
```caddy
# La Craia Micro-Relay WebSocket para Van / 5G
lacraia-relay.2lp.in {
	reverse_proxy lacraia_relay:8090
}
```

---

## 3. Critérios de Verificação Automatizada
- [ ] O arquivo `obione/stacks/relay/compose.yml` deve existir e declarar o serviço `lacraia_relay`.
- [ ] A imagem `gambi.2lp.in/lumen/lacraia:latest` deve estar configurada.
- [ ] O comando `relay` com porta 8090 deve estar declarado.
- [ ] O arquivo `obione/stacks/infra/static/caddy/Caddyfile` deve conter o bloco `lacraia-relay.2lp.in` com `reverse_proxy lacraia_relay:8090`.
- [ ] O arquivo de teste `tests/infra/test_obione_relay_stack.sh` deve auditar com sucesso os manifestos.
