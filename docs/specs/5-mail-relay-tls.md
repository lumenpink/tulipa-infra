# Especificação Técnica: Suporte a TLS Autocontido no SMTP Relay do Obione

- **Ticket**: [#5](https://github.com/lumenpink/baquara/issues/5)
- **Status**: Em Desenvolvimento
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
O nó de borda `obione` executa o container `mail_relay` (Postfix) responsável por receber mensagens dos domínios do cluster (`2lp.in`, `whostyles.org`, `lohn.in`, `lumen.pink`) na porta 25 pública e repassá-las via túnel Tailscale ao servidor local `obizero` (`100.69.210.39:25`).

Anteriormente, o `smtpd_tls_security_level` estava em `none` para contornar rejeições `454 4.7.0 TLS not available due to local problem` causadas pela ausência de certificados TLS.

Para restabelecer criptografia moderna em trânsito e interoperabilidade total com grandes MTAs (Google, Microsoft):
1. O relay deve emitir e manter certificados TLS válidos emitidos pela Let's Encrypt para o FQDN canônico de MX: `mx.2lp.in`.
2. A solução deve ser **100% autocontida em containers Docker**, sem depender de scripts ou cron no sistema operacional hospedeiro (*zero poluição do bare server*).
3. A emissão deve aproveitar o `caddy_edge` existente no `obione`, compartilhando o volume de certificados com o container `mail_relay`.
4. A recarga periódica de certificados deve ocorrer em loop de 24h em background no próprio `entrypoint.sh` do Postfix.

---

## 2. Contrato Técnico e Invariantes

### 2.1 Emissão Automática ACME via Caddy (`obione/stacks/infra/static/caddy/Caddyfile`)
- Declaração explícita de endpoint HTTP para o host de MX:
  ```caddy
  mx.2lp.in {
      respond "OK" 200
  }
  ```
- O Caddy gerencia o ciclo de vida completo via desafio HTTP-01 na porta 80 e armazena os certificados em:
  `data/caddy/caddy/certificates/acme-v02.api.letsencrypt.org-directory/mx.2lp.in/`

### 2.2 Mapeamento de Volume no Docker Compose (`obione/stacks/mail-relay/compose.yml`)
- O volume de certificados do Caddy deve ser montado em modo somente leitura (`:ro`) no `mail_relay`:
  ```yaml
  volumes:
    - ./data/spool:/var/spool/postfix
    - ./data/mail_log:/var/log
    - ../infra/data/caddy/caddy/certificates/acme-v02.api.letsencrypt.org-directory/mx.2lp.in:/etc/postfix/certs:ro
  ```

### 2.3 Parâmetros de Criptografia no Postfix (`obione/stacks/mail-relay/static/main.cf.template`)
- Habilitação de STARTTLS oportunista:
  ```ini
  smtpd_tls_security_level = may
  smtp_tls_security_level = may
  smtpd_tls_protocols = !SSLv2, !SSLv3, !TLSv1, !TLSv1.1
  smtpd_tls_mandatory_protocols = !SSLv2, !SSLv3, !TLSv1, !TLSv1.1
  smtpd_tls_ciphers = medium
  smtpd_tls_loglevel = 1
  smtpd_tls_received_header = yes
  smtpd_tls_cert_file = /etc/postfix/certs/mx.2lp.in.crt
  smtpd_tls_key_file = /etc/postfix/certs/mx.2lp.in.key
  ```
- Preservação da resiliência de fila infinita:
  ```ini
  maximal_queue_lifetime = 0
  bounce_queue_lifetime = 0
  ```

### 2.4 Recarga Periódica no Entrypoint (`obione/stacks/mail-relay/static/entrypoint.sh`)
- Execução de loop desacoplado em background dentro do container:
  ```bash
  (
      while true; do
          sleep 86400
          /usr/sbin/postfix reload 2>/dev/null || true
      done
  ) &
  ```

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] Teste estático valida presença do bloco `mx.2lp.in` no `Caddyfile` do `obione`.
- [ ] Teste estático valida declaração do volume de certificados no `compose.yml` do `mail-relay`.
- [ ] Teste estático valida diretivas `smtpd_tls_security_level = may` e caminhos de certificado no `main.cf.template`.
- [ ] Teste estático valida parâmetros `maximal_queue_lifetime = 0` e `bounce_queue_lifetime = 0`.
- [ ] Teste estático valida presença do loop de recarga diária (86400s) no `entrypoint.sh`.
