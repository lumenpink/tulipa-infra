# Hardening de Relay, TLS 1.3 e Autenticação IMAP/SMTP

Este documento consolida as decisões arquiteturais, procedimentos e configurações de segurança aplicadas ao servidor de e-mail (**Docker Mailserver - DMS**) e ao webmail (**SnappyMail**) no nó `obizero`.

---

## 1. Zero-Trust de Relay no Postfix

### Problema Anterior
Anteriormente, o Postfix confiava em `mynetworks` para autorizar envio de mensagens sem autenticação:
`smtpd_relay_restrictions = permit_mynetworks permit_sasl_authenticated defer_unauth_destination`
Como `mynetworks` englobava redes locais (Docker `172.16.0.0/12`, Tailscale `100.64.0.0/10` e LAN `192.168.0.0/16`), qualquer container ou dispositivo na rede local conseguia disparar e-mails para domínios de terceiros (ex: `@gmail.com`) sem fornecer credenciais.

### Solução Aplicada
No arquivo `/home/lumen/stacks/mail/static/dms/config/postfix-main.cf`:
```text
# Confia nas redes privadas apenas para tráfego e entregas internas
mynetworks = 127.0.0.0/8, [::1]/128, 100.64.0.0/10, 172.16.0.0/12, 192.168.0.0/16

# Exige autenticação SASL para qualquer relay externo (Zero Trust)
smtpd_relay_restrictions = permit_sasl_authenticated, reject_unauth_destination
```

### Comportamento em Produção
* **Envio Externo sem Autenticação:** Sumariamente rejeitado (`554 5.7.1 Relay access denied`), mesmo que a conexão venha de `127.0.0.1`, LAN, Tailscale ou Docker.
* **Recebimento de E-mails Locais (MX):** Aceito normalmente (`250 2.1.5 Ok`) tanto para MTAs da internet quanto para daemons locais de alerta (`postmaster@lumen.pink`).

---

## 2. Terminação TLS 1.3 e Renovação Automática

### Protocolo e Portas (RFC 8314)
Seguindo as diretrizes modernas do IETF (RFC 8314):
* **Porta 993 (IMAPS):** TLS implícito desde o início da conexão (evita ataques de downgrade *STRIPTLS* da porta 143).
* **Porta 465 (SMTPS):** TLS implícito para submissão autenticada.
* **Porta 587 (Submission):** Upgrade STARTTLS com cifra intermediária TLS 1.3.

### Integração dos Certificados Let's Encrypt
Os certificados gerados pelo Caddy em `/home/lumen/stacks/infra/data/caddy/caddy/certificates/.../mail.lumen.pink/` foram montados como somente-leitura no container:
```yaml
volumes:
  - /home/lumen/stacks/infra/data/caddy/caddy/certificates/acme-v02.api.letsencrypt.org-directory:/etc/caddy-certs:ro
environment:
  - SSL_TYPE=manual
  - SSL_CERT_PATH=/etc/caddy-certs/mail.lumen.pink/mail.lumen.pink.crt
  - SSL_KEY_PATH=/etc/caddy-certs/mail.lumen.pink/mail.lumen.pink.key
  - TLS_LEVEL=intermediate
```

### Fluxo de Renovação Contínua (Zero Downtime)
1. O Caddy renova o certificado ACME 30 dias antes do vencimento.
2. O daemon interno do DMS (`check-for-changes.sh`) calcula o hash SHA-512 de `SSL_CERT_PATH` a cada 2 segundos.
3. Detectada a alteração, o DMS copia os novos arquivos para `/etc/dms/tls/` e dispara:
   * `postfix reload`
   * `dovecot reload`
4. Os novos certificados entram em operação sem reiniciar o container.

---

## 3. Autenticação Transparente do SnappyMail no SMTP

Mesmo com a exigência estrita de autenticação SASL para relay, o SnappyMail continua funcionando com SSO transparente (Authelia):
* O usuário efetua login via Authelia (`Remote-Email`).
* O plugin `proxy-auth` do SnappyMail abre a sessão com o Master User do Dovecot (`hi@lumen.pink*snappymaster`).
* Nas configurações de domínio (`lumen.pink.json` e `lohn.in.json`):
  * `"port": 587`
  * `"useAuth": true`
* O SnappyMail envia as credenciais do Master User ao Postfix, que valida contra o socket `private/auth` do Dovecot e aprova a autenticação com código `235 Authentication successful`.

---

## 4. Geração Automática de Chaves OpenPGP no Ishcondidim

O milter **Ishcondidim** (em Rust) intercepta os e-mails na submissão:
* Verifica se o remetente pertence aos domínios oficiais (`lumen.pink`, `lohn.in`, `2lp.in`, `whostyles.org`).
* Se não houver par de chaves em `/var/lib/ishcondidim/keys/<email>.{sec,pub}`, o milter **gera automaticamente** na hora um par de chaves assimétricas **Ed25519 (assinatura) + X25519 (criptografia)**.
* Adiciona o cabeçalho `Autocrypt: addr=...; prefer-encrypt=mutual; keydata=...` codificado em Base64.
* Permissões: Chave privada salva com `0600` e chave pública com `0644`.
