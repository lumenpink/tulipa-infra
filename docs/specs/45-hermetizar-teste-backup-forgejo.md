# Especificação: Hermetização do Teste de Backup do Forgejo

- **ID do Ticket:** #45
- **Status:** Aprovado
- **Autor:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
A rotina de backup do Forgejo (`scripts/backup_forgejo.sh`) efetua snapshot consistente da base SQLite e compacta as configurações `app.ini`.
No entanto, o teste de integração `tests/infra/test_backup_forgejo.sh` falhava na CI e em ambientes sem montagem do disco rígido externo (`/media/hd1/forgejo/data/forgejo.db`), pois não definia a variável de ambiente `FORGEJO_DIR`, assumindo a base de produção do host.

## 2. Requisitos Técnicos
1. **Ambiente Temporário Isolado (Fixture SQLite & Config):**
   - O teste deve provisionar um diretório temporário para a origem (`TEST_FORGEJO_DIR=$(mktemp -d)`).
   - Deve criar uma base SQLite válida em `$TEST_FORGEJO_DIR/data/forgejo.db` contendo tabelas e dados representativos de teste.
   - Deve criar um arquivo de configuração de teste em `$TEST_FORGEJO_DIR/custom/conf/app.ini`.
2. **Execução Hermética:**
   - Invocação do script com variáveis explícitas:
     `FORGEJO_DIR="$TEST_FORGEJO_DIR" BACKUP_DEST_DIR="$TEST_BACKUP_DIR" bash "$BACKUP_SCRIPT"`
3. **Validação e Integridade:**
   - Garantir a geração do tarball `forgejo-backup-*.tar.gz`.
   - Garantir a presença de `forgejo.db` e `app.ini` no tarball.
   - Extrair a base restaurada e validar com `sqlite3 ... "PRAGMA integrity_check;" == "ok"`.
4. **Validação de Resiliência (Caminho de Falha / Mutação):**
   - Executar o script apontando `FORGEJO_DIR` para um diretório vazio/inexistente.
   - O script deve falhar com exit code `1` e emitir mensagem de erro no stderr sobre banco de dados não encontrado.

## 3. Critérios de Aceitação & Rastreabilidade DD-TDD
- [x] **Fase 1 - Ticket:** Criado ticket #45 no Forgejo.
- [x] **Fase 2 - Branch:** Criada branch dedicada `fix/45-hermetizar-teste-backup-forgejo`.
- [x] **Fase 3 - Doc/Spec:** Especificação formal elaborada neste documento.
- [x] **Fase 4 - Red Test:** Validação prévia da falha por ausência de isolamento de banco.
- [x] **Fase 5 - Green Implement:** Fixture SQLite mock e config isolados implementados no teste.
- [x] **Fase 6 - Refactor:** Limpeza de traps, temporários e aprimoramento da mensagem de persistência.
- [x] **Fase 7 - Mutation Test:** Cobertura de aborto gracioso com banco ausente ou corrompido.
- [x] **Fase 8 - Quality Gate:** Validação via `cccp check --strict` e 28 suítes shell.
- [ ] **Fase 9 - Close:** Fechamento do ticket e merge via CCCP sob autorização.
