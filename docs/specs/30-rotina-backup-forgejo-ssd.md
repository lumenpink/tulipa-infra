# Especificação: Rotina Resiliente de Backup do Forgejo para o SSD Interno

- **ID do Ticket:** #1
- **Status:** Aprovado
- **Autor:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
A stack do Forgejo (`https://git.2lp.in`) opera com persistência de dados em `/media/hd1/forgejo`.
Discos externos e barramentos USB/SATA removíveis estão sujeitos a desconexões esporádicas. Para garantir autonomia dos dados e resiliência a desastres sem sobrecarregar a partição raiz `/`, implementa-se uma rotina de snapshot a quente do SQLite e metadados de configuração no SSD interno.

## 2. Requisitos Técnicos
1. **Verificação de Montagem:**
   - O script deve checar se `/media/hd1/forgejo/data/forgejo.db` está acessível antes de prosseguir.
   - Caso o disco não esteja montado, abortar com código de saída 1 e registrar erro claro.
2. **Snapshot a Quente:**
   - Efetuar backup consistente do SQLite sem travar o container utilizando o comando nativo:
     `sqlite3 /media/hd1/forgejo/data/forgejo.db ".backup <dest_db>"`
3. **Compactação de Configurações & Segredos:**
   - Arquivar `custom/conf/app.ini` junto com o snapshot em arquivo compactado `.tar.gz`.
4. **Armazenamento e Rotação no SSD:**
   - Diretório de destino: `/home/lumen/.local/share/forgejo-backup`.
   - Manter retenção de 7 dias, removendo backups mais antigos que 7 dias para garantir ocupação máxima inferior a 150 MB.
5. **Automação:**
   - O script deve suportar execução manual ou agendada (via cron/cleaner).

## 3. Critérios de Aceitação
- `bash /home/lumen/src/baquara-infra/scripts/backup_forgejo.sh` gera o arquivo `forgejo-backup-YYYY-MM-DD_HHMMSS.tar.gz`.
- A integridade do SQLite de backup é validada com `PRAGMA integrity_check`.
- Apenas os últimos 7 backups diários são mantidos no diretório.
