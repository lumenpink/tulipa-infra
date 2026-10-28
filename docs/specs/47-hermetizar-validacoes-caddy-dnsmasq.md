# Especificação: Hermetização de Validações Caddy e Dnsmasq via STDIN

- **ID do Ticket:** #47
- **Status:** Em Andamento
- **Autor:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
A esteira de integração contínua (Forgejo Actions) do repositório `baquara-infra` executa os testes em um ambiente Docker-out-of-Docker (DooD), onde o container de execução compartilha o `/var/run/docker.sock` do host, mas possui sistema de arquivos isolado sob `/workspace/lumen/baquara-infra`.

Quando testes executam `docker run -v "$ARQUIVO:/etc/..."`:
- O daemon Docker do host interpreta o caminho de origem a partir do sistema de arquivos do host.
- Como `/workspace/lumen/baquara-infra/...` não existe no host, o daemon cria automaticamente um diretório vazio no caminho solicitado.
- Ao tentar validar o arquivo, binários como Caddy (`caddy adapt`, `caddy validate`) e dnsmasq (`dnsmasq --test`) encontram um diretório em vez de um arquivo de texto, causando falha imediata na esteira.

Conforme demonstrado no Ticket #43, o mecanismo canônico, hermético e portável para validação de sintaxe é a passagem de conteúdo via `stdin` (`/dev/stdin` ou `-`).

## 2. Requisitos Técnicos
1. **Padronização do Caddy adapt:**
   Substituir:
   ```bash
   docker run --rm -e CF_TOKEN=... -v "$CADDYFILE:/etc/caddy/Caddyfile" caddy:custom-cloudflare caddy adapt --config /etc/caddy/Caddyfile
   ```
   Por:
   ```bash
   cat "$CADDYFILE" | docker run --rm -i -e CF_TOKEN=... caddy:custom-cloudflare caddy adapt --adapter caddyfile --config -
   ```

2. **Padronização do Caddy validate:**
   Substituir:
   ```bash
   docker run --rm -v "$CADDYFILE:/etc/caddy/Caddyfile" caddy:alpine caddy validate --config /etc/caddy/Caddyfile
   ```
   Por:
   ```bash
   cat "$CADDYFILE" | docker run --rm -i caddy:alpine caddy validate --adapter caddyfile --config -
   ```

3. **Padronização do Dnsmasq test:**
   Substituir:
   ```bash
   docker run --rm -v "$DNSMASQ_CONF:/etc/dnsmasq.conf:ro" strm/dnsmasq:latest --test
   ```
   Por:
   ```bash
   cat "$DNSMASQ_CONF" | docker run --rm -i strm/dnsmasq:latest --test -C /dev/stdin
   ```

4. **Escopo de Arquivos:**
   Aplicar a substituição hermética em todos os 12 scripts de testes de infra e mídia:
   - `tests/infra/test_joaju_reconciliation.sh`
   - `tests/infra/test_obizero_forgejo_stack.sh`
   - `tests/infra/test_obione_dockge_removal.sh`
   - `tests/infra/test_obione_status_page.sh`
   - `tests/infra/test_obizero_ai_gateway_stack.sh`
   - `tests/infra/test_obizero_crates_cache.sh`
   - `tests/infra/test_obizero_lacraia_stack.sh`
   - `tests/infra/test_obizero_lauda_caddy.sh`
   - `tests/media/test_arr_pipeline.sh`
   - `tests/media/test_jellyfin_qbittorrent.sh`
   - `tests/media/test_manga_pipeline.sh`
   - `tests/media/test_unmanic_pipeline.sh`

5. **Sanitização de Artefatos:**
   Remover diretórios fantasmas criados no host pelo Docker em `/workspace`.

## 3. Critérios de Aceitação & Rastreabilidade DD-TDD
- [x] **Fase 1 - Ticket:** Criado ticket #47 no Forgejo (`lumen/baquara-infra`).
- [x] **Fase 2 - Branch:** Criada branch dedicada `fix/47-hermetizar-validacao-caddy-dnsmasq`.
- [x] **Fase 3 - Doc/Spec:** Especificação formal elaborada neste documento.
- [ ] **Fase 4 - Red Test:** Validação comprovando a falha de bind mount em ambiente isolado/simulado.
- [ ] **Fase 5 - Green Implement:** Implementação do padrão hermético via STDIN em todos os 12 testes.
- [ ] **Fase 6 - Refactor:** Limpeza, padronização e remoção de resíduos órfãos em `/workspace`.
- [ ] **Fase 7 - Mutation Test:** Comprovação de sensibilidade dos testes com injeção de erros sintáticos via STDIN.
- [ ] **Fase 8 - Quality Gate:** Auditoria `cccp check --strict` e 28 suítes verdes.
- [ ] **Fase 9 - Close:** Merge via `cccp merge` e fechamento do ticket.
