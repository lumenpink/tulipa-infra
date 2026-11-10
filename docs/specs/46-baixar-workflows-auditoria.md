# Especificação: Download Canônico de Workflows para Auditoria Cruzada

- **ID do Ticket:** #46
- **Status:** Aprovado
- **Autor:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
O script `tests/infra/test_gost_workflows_audit.sh` foi concebido para validar a conformidade das esteiras dos repositórios `gost` e `gost-ci`.
Anteriormente, o script assumia o layout local do host (`../gost-ci` e `../gost`), falhando em ambientes conteinerizados ou de CI onde o repositório é clonado de forma isolada.

Conforme diretriz técnica: **não deve ser utilizado nenhum bind/mount ou caminho local de repositórios vizinhos**. O teste deve **sempre baixar os arquivos de workflow** diretamente do endpoint canônico da forja independente (`gambi.2lp.in`) para um diretório temporário efêmero.

## 2. Requisitos Técnicos
1. **Download Estrito via HTTP(S) Independente:**
   - Criar diretório efêmero via `mktemp -d` com `trap 'rm -rf ...' EXIT`.
   - Baixar os arquivos necessários via `curl -fsSL`:
     - `https://gambi.2lp.in/lumen/gost-ci/raw/branch/main/.forgejo/workflows/build-images.yml`
     - `https://gambi.2lp.in/lumen/gost-ci/raw/branch/main/.forgejo/workflows/sync-mirrors.yml`
     - `https://gambi.2lp.in/lumen/gost/raw/branch/main/.forgejo/workflows/ci.yml`
2. **Hermeticidade Total:**
   - Eliminar qualquer referência a `$REPO_ROOT/..` ou caminhos do host.
   - O teste deve ser 100% autodeterminado e executável em qualquer ambiente (host, container, CI).
3. **Validação das Asserções:**
   - Preservar todas as auditorias: ausência de `docker.io`/`DOCKERHUB`, uso de `actions/checkout@v4`, publicação exclusiva em `gambi.2lp.in`, fail-fast de token e ausência de deploy no Codeberg Pages.
4. **Testes de Mutação:**
   - Executar os testes de mutação nos arquivos baixados no diretório efêmero.

## 3. Critérios de Aceitação & Rastreabilidade DD-TDD
- [x] **Fase 1 - Ticket:** Criado ticket #46 no Forgejo (`lumen/baquara-infra`).
- [x] **Fase 2 - Branch:** Criada branch dedicada `fix/46-baixar-workflows-auditoria`.
- [x] **Fase 3 - Doc/Spec:** Especificação formal elaborada neste documento.
- [x] **Fase 4 - Red Test:** Execução comprovando a falha do modelo anterior dependente de pastas locais.
- [x] **Fase 5 - Green Implement:** Download canônico implementado em `test_gost_workflows_audit.sh`.
- [x] **Fase 6 - Refactor:** Limpeza e padronização com fail-fast no download e remoção de caminhos locais.
- [x] **Fase 7 - Mutation Test:** Mutações de injeção de `docker.io` e `Codeberg Pages` capturadas.
- [x] **Fase 8 - Quality Gate:** Auditoria `cccp check --strict` e 28 suítes verdes.
- [x] **Fase 9 - Close:** Merge via `cccp merge` e fechamento do ticket.
