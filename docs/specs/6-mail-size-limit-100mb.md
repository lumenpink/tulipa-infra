# Especificação Técnica: Limite de Tamanho de E-mails para 100MB

- **Ticket**: [#6](https://github.com/lumenpink/baquara/issues/6)
- **Status**: Proposto / Em Especificação
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
O cluster Baquara opera com entrega e recepção de e-mails distribuída entre dois nós:
1. `obione`: VPS edge executando o `mail-relay` Postfix store-and-forward.
2. `obizero`: Nó central homelab executando `docker-mailserver` (Postfix + Dovecot).

Atualmente, o limite de mensagens no `mail-relay` é de 50MB (`52428800` bytes) e no servidor central segue os padrões menores do `docker-mailserver` (10MB). Para permitir intercâmbio de arquivos e mensagens pesadas sem falhas de entrega, é necessário estabelecer um contrato unificado de **100MB** (`104857600` bytes) em toda a malha.

---

## 2. Contrato Técnico e Invariantes

### 2.1 Postfix Central (`obizero`)
- Arquivo de configuração: `obizero/stacks/mail/static/dms/config/postfix-main.cf`
- Invariantes:
  - `message_size_limit = 104857600` (100 * 1024 * 1024 bytes).
  - `mailbox_size_limit = 0` (ilimitado, para evitar que o limite de caixa de correio bloqueie mensagens menores ou iguais ao tamanho máximo permitido).

### 2.2 Dovecot Central (`obizero`)
- Arquivo de configuração: `obizero/stacks/mail/static/dms/config/dovecot.cf`
- Invariantes:
  - Configuração do bloco `plugin`:
    ```ini
    plugin {
      quota_max_mail_size = 100M
    }
    ```

### 2.3 Postfix Store-and-Forward Relay (`obione`)
- Arquivo de configuração: `obione/stacks/mail-relay/static/main.cf.template`
- Invariantes:
  - `message_size_limit = 104857600` (substituindo o antigo valor de 52428800 bytes).

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] Teste unitário/estático valida que `postfix-main.cf` possui exatamente `message_size_limit = 104857600` e `mailbox_size_limit = 0`.
- [ ] Teste estático valida que `main.cf.template` em `obione` possui `message_size_limit = 104857600`.
- [ ] Teste estático valida que `dovecot.cf` possui a diretiva `quota_max_mail_size = 100M`.
