# Especificação: Remoção de Script e Teste Obsoleto de Migração para o Codeberg

- **ID do Ticket:** #50
- **Status:** Concluído
- **Autor:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
O script `scripts/migrate_to_codeberg.sh` e o respectivo teste de integração `tests/meta/test_codeberg_migration_plan.sh` foram implementados na especificação #21 quando avaliava-se a migração do repositório para o Codeberg.

Com a consolidação definitiva da forja própria independente `gambi.2lp.in` (Forgejo do Baquara Homelab) e o desacoplamento de dependências externas, o planejamento de migração para o Codeberg perdeu seu propósito, tornando o script e sua suíte de validação obsoletos.

Além disso, a tentativa de execução do script na esteira de CI gerava dependências artificiais de ferramentas como `gh` e `tea`.

## 2. Requisitos Técnicos
1. **Remoção de Código:**
   - Excluir o script `scripts/migrate_to_codeberg.sh`.
   - Excluir a suíte de teste `tests/meta/test_codeberg_migration_plan.sh`.
   - Se o diretório `tests/meta/` ficar vazio, removê-lo.
2. **Atualização Documental:**
   - Marcar o status da especificação histórica `docs/specs/21-plan-codeberg-migration.md` como "Obsoleto / Descomissionado pelo Ticket #50".
3. **Integridade da Suíte de Testes:**
   - As 27 suítes ativas restantes devem executar e passar com 100% GREEN tanto no ambiente local quanto na esteira automatizada.

## 3. Critérios de Aceitação & Rastreabilidade DD-TDD
- [x] **Fase 1 - Ticket:** Criado ticket #50 no Forgejo (`lumen/baquara-infra`).
- [x] **Fase 2 - Branch:** Criada branch dedicada `refactor/50-remover-migracao-codeberg`.
- [x] **Fase 3 - Doc/Spec:** Especificação formal elaborada neste documento.
- [x] **Fase 4 - Red Test:** Verificação prévia da presença do script/teste obsoleto no repositório.
- [x] **Fase 5 - Green Implement:** Remoção efetiva do script e do teste.
- [x] **Fase 6 - Refactor:** Atualização de documentação histórica e CHANGELOG.
- [x] **Fase 7 - Mutation Test:** Confirmação da inexistência de referências órfãs nos scripts ativos.
- [x] **Fase 8 - Quality Gate:** Auditoria `cccp check --strict` e 27 suítes verdes.
- [x] **Fase 9 - Close:** Merge via `cccp merge` e fechamento do ticket.
