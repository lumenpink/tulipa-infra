# Implementação de SSO Transparente no SnappyMail (Authelia + Dovecot Master User)

Este documento detalha todos os procedimentos, decisões arquiteturais e correções de sintaxe adotados para habilitar **Single Sign-On (SSO) transparente** no webmail **SnappyMail** integrado ao ecossistema **Authelia**, **LLDAP** e **Docker Mailserver (DMS)** do homelab Baquara.

---

## 1. Visão Geral da Arquitetura

O objetivo é que, ao efetuar login no portal central de autenticação (**Authelia**), o usuário acesse `https://mail.lohn.in` (ou `https://mail.lumen.pink`) e o webmail abra diretamente a caixa de correio correspondente (`hi@lumen.pink`), sem exibir tela de login e sem solicitar senha de email.

```mermaid
sequenceDiagram
    autonumber
    actor User as Usuário (Browser)
    participant Caddy as Caddy Reverse Proxy
    participant Auth as Authelia SSO
    participant Webmail as SnappyMail (Webmail)
    participant Dovecot as Docker Mailserver (Dovecot 2.4)

    User->>Caddy: GET https://mail.lohn.in/
    Caddy->>Auth: forward_auth (/api/authz/forward-auth)
    Auth-->>Caddy: 200 OK + Header: Remote-Email: hi@lumen.pink
    Caddy->>Webmail: Proxy request + Header Remote-Email
    Webmail->>Webmail: Plugin ProxyAuth detecta header Remote-Email
    Webmail->>Webmail: Redireciona browser para /?ProxyAuth
    Webmail->>Dovecot: IMAP LOGIN "hi@lumen.pink*snappymaster" "Snappy@Master2026!"
    Dovecot->>Dovecot: passdb passwd-file valida master user
    Dovecot-->>Webmail: IMAP OK (Autenticado como hi@lumen.pink)
    Webmail-->>User: 302 Found (Set-Cookie smsession/smaccount) -> INBOX aberta!
```

---

## 2. Componentes e Decisões Técnicas

### 2.1. O Desafio do Webmail com SSO
Protocolos de email tradicionais (IMAP/SMTP) exigem credenciais para abrir a caixa de mensagens. Em um fluxo SSO padrão (como OAuth2/OIDC ou Forward Auth), o webmail recebe apenas claims ou headers HTTP afirmando quem é o usuário, mas **não possui a senha do mailbox**.

A solução adotada foi o mecanismo de **Master User** (usuário mestre) do Dovecot combinado com o plugin **ProxyAuth** do SnappyMail.

---

## 3. Procedimentos Adotados Passo a Passo

### Passo 1: Configuração do Master User no Dovecot (DMS)

O Docker Mailserver utiliza o **Dovecot 2.4.x**. A versão 2.4 introduziu alterações profundas na sintaxe do arquivo de configuração em relação ao Dovecot 2.3:
- Nomes de seções `passdb` tornaram-se obrigatórios (ex: `passdb passdb-snappymaster { ... }`).
- A diretiva antiga `args` foi substituída por `passwd_file_path`.
- Diretivas obsoletas do 2.3 como `pass = yes`, `skip = authenticated` e `deny = no` foram descontinuadas e causam falha crítica de inicialização no 2.4.

#### Procedimentos:
1. **Geração do Hash de Senha:**
   Gerado hash SHA-512 crypt para o usuário mestre `snappymaster`:
   ```bash
   doveadm pw -s SHA512-CRYPT -u snappymaster
   # Hash: {SHA512-CRYPT}$6$9PHXA8vX5TgFCOwY$OZmY.1ngTFHEQjnJrSiRTiJW0K2Jap2PMZ61N5LpSw0x02vNFTUQH9viYFehIdsg22aJlzS9N0q7rB8sxfDYN.
   ```

2. **Criação do arquivo de credenciais:**
   Criado `/home/lumen/stacks/mail/static/dms/config/dovecot-master-users`:
   ```text
   snappymaster:{SHA512-CRYPT}$6$9PHXA8vX5TgFCOwY$OZmY.1ngTFHEQjnJrSiRTiJW0K2Jap2PMZ61N5LpSw0x02vNFTUQH9viYFehIdsg22aJlzS9N0q7rB8sxfDYN.
   ```

3. **Inclusão no `dovecot.cf`:**
   Adicionado ao final de `/home/lumen/stacks/mail/static/dms/config/dovecot.cf`:
   ```text
   auth_master_user_separator = *

   passdb passdb-snappymaster {
     driver = passwd-file
     master = yes
     passwd_file_path = /tmp/docker-mailserver/dovecot-master-users
   }
   ```

4. **Validação:**
   Executado teste de autenticação via CLI:
   ```bash
   docker exec mailserver doveadm auth test 'hi@lumen.pink*snappymaster' 'Snappy@Master2026!'
   # Retorno: passdb: hi@lumen.pink*snappymaster auth succeeded
   ```

---

## 4. Prevenção de Falsos Positivos no Fail2ban (Whitelist de Redes Internas)

Para evitar que quedas de sessão, reconfigurações ou erros transitórios de credenciais no SnappyMail causem o banimento do container `webmail` pelo `fail2ban` no container `mailserver`, as redes locais e sub-redes Docker internas devem ser explicitamente ignoradas em `fail2ban-jail.cf`:

```ini
[DEFAULT]
ignoreip = 127.0.0.1/8 ::1 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10
```

---

## 5. Integração com o Caddy Proxy

No `/home/lumen/stacks/infra/static/caddy/Caddyfile`:

1. O snippet `authelia_auth` repassa os cabeçalhos autenticados:
   ```caddy
   (authelia_auth) {
       forward_auth aaa:9091 {
           uri /api/authz/forward-auth
           copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
       }
       handle_errors {
           @unauthorized expression `{err.status_code} == 401`
           redir @unauthorized https://auth.{labels.1}.{labels.0}/?rd={scheme}://{host}{uri}
       }
   }
   ```
2. A rota do webmail protege o acesso e repassa para o container:
   ```caddy
   mail.{$DOMAIN:lohn.in}, mail.lumen.pink {
       import vpn_only
       import authelia_auth
       reverse_proxy webmail:8888
   }
   ```
