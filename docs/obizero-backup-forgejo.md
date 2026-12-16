# Rotina Resiliente de Backup do Forgejo (Gambi) para SSD

Documento permanente consolidado a partir do ticket #30 (ref. original #1).

## 1. Contexto

A stack do Forgejo/Gambi (`https://gambi.2lp.in`) opera com persistência de dados em `/media/hd1/forgejo` (discos externos sujeitos a desconexões esporádicas). Para garantir autonomia dos dados e resiliência a desastres sem sobrecarregar a partição raiz `/`, a rotina `scripts/backup_forgejo.sh` executa snapshot a quente do SQLite e metadados de configuração no SSD interno.

## 2. Contrato Técnico

1. **Verificação de Montagem:**
   - Checa se `/media/hd1/forgejo/data/forgejo.db` está acessível antes de prosseguir.
   - Caso o disco não esteja montado, aborta com código de saída `1` e registra erro claro.
2. **Snapshot a Quente:**
   - Backup consistente do SQLite sem travar o container utilizando:
     `sqlite3 /media/hd1/forgejo/data/forgejo.db ".backup <dest_db>"`
   - Integridade do SQLite de backup validada com `PRAGMA integrity_check`.
3. **Compactação de Configurações e Segredos:**
   - Arquiva `custom/conf/app.ini` junto com o snapshot em `forgejo-backup-YYYY-MM-DD_HHMMSS.tar.gz`.
4. **Armazenamento e Rotação no SSD:**
   - Diretório de destino: `/home/lumen/.local/share/forgejo-backup`.
   - Retenção de 7 dias, removendo backups mais antigos para manter ocupação máxima inferior a 150 MB.
5. **Automação:**
   - Suporta execução manual ou agendada via cron/cleaner.
