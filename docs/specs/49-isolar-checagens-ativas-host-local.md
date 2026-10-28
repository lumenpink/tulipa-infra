# Especificação: Isolar Checagens Ativas de Produção no Host Local

- **ID do Ticket:** #49
- **Status:** Em Andamento
- **Autor:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
Nos scripts de teste do pipeline de mídia (`test_arr_pipeline.sh`, `test_manga_pipeline.sh`, `test_unmanic_pipeline.sh`), existem seções designadas como *validações ativas em produção*:
Elas testam a conectividade real contra portas locais (`http://127.0.0.1:<porta>`) e comandos internos via `docker exec`, condicionadas à existência dos containers no comando `docker ps`.

Em ambientes de integração contínua (Forgejo Actions), o runner compartilha o socket `/var/run/docker.sock` do host (DooD). Com isso:
1. `docker ps` retorna com sucesso porque os containers de produção estão rodando no host.
2. O script tenta efetuar requisições `curl` para `127.0.0.1`.
3. No container do runner, o loopback `127.0.0.1` é isolado do host e, adicionalmente, a presença de variáveis como `http_proxy` (usada para cache de pacotes no runner) intercepta a requisição, retornando HTTP 403.

Essas checagens de produção no host devem ser estritamente desabilitadas quando a execução ocorrer dentro de um container Docker ou ambiente de CI.

## 2. Requisitos Técnicos
1. **Guarda de Isolamento de Ambiente:**
   Nos três arquivos afetados, atualizar a condição de ativação:
   Substituir:
   ```bash
   if command -v docker >/dev/null 2>&1 && docker ps --format '{{.Names}}' | grep -q "^<servico>$"; then
   ```
   Por:
   ```bash
   if [[ ! -f /.dockerenv ]] && [[ -z "${CI:-}" ]] && command -v docker >/dev/null 2>&1 && docker ps --format '{{.Names}}' | grep -q "^<servico>$"; then
   ```

2. **Arquivos Afetados:**
   - `tests/media/test_arr_pipeline.sh`
   - `tests/media/test_manga_pipeline.sh`
   - `tests/media/test_unmanic_pipeline.sh`

3. **Preservação no Host:**
   Em execuções manuais ou locais de auditoria no próprio host (fora do Docker e fora de CI), os testes continuam validando normalmente a integridade e conectividade dos serviços em produção.

## 3. Critérios de Aceitação & Rastreabilidade DD-TDD
- [x] **Fase 1 - Ticket:** Criado ticket #49 no Forgejo (`lumen/baquara-infra`).
- [x] **Fase 2 - Branch:** Criada branch dedicada `fix/49-isolar-checagens-ativas-host-local`.
- [x] **Fase 3 - Doc/Spec:** Especificação formal elaborada neste documento.
- [ ] **Fase 4 - Red Test:** Comprovação da tentativa de execução das checagens locais em ambiente simulado de container.
- [ ] **Fase 5 - Green Implement:** Aplicação das guardas herméticas nos 3 arquivos.
- [ ] **Fase 6 - Refactor:** Atualização de CHANGELOG e rastreabilidade.
- [ ] **Fase 7 - Mutation Test:** Verificação de que alterações nas guardas geram comportamento esperado.
- [ ] **Fase 8 - Quality Gate:** Auditoria `cccp check --strict` e 28 suítes verdes.
- [ ] **Fase 9 - Close:** Merge via `cccp merge` e fechamento do ticket.
