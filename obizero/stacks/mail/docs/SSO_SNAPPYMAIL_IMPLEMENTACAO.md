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

### Passo 2: Instalação do Plugin ProxyAuth no SnappyMail

O SnappyMail possui um plugin oficial chamado `proxy-auth` (localizado no repositório GitHub do projeto sob `plugins/proxy-auth`).

#### Procedimentos:
1. Download do plugin e script frontend:
   - `index.php` -> lógica de interceptação e login.
   - `js/auto-login.js` -> script injetado no navegador que detecta a presença do usuário autenticado no header e dispara o redirecionamento para `/?ProxyAuth`.
2. Os arquivos foram organizados em:
   `/var/lib/snappymail/_data_/_default_/plugins/proxy-auth/`
3. Ajustadas as permissões para o usuário do container Alpine (`www-data:www-data`, UID/GID `82:82`).

---

### Passo 3: Configuração e Criptografia do Plugin

O SnappyMail armazena as configurações de plugins no diretório:
`/var/lib/snappymail/_data_/_default_/configs/plugin-proxy-auth.json`

Campos sensíveis declarados com `SetEncrypted()` no plugin precisam ser obrigatoriamente criptografados com o `APP_SALT` gerado na instalação do SnappyMail.

#### Descoberta do Salt Real:
O `APP_SALT` é derivado de `SALT.php` concatenado com o caminho base `_default_`. No container em execução:
- `APP_SALT = 59a20fa43a23ca9a8220bbba487a0a0e`

#### Estrutura do arquivo gerado (`plugin-proxy-auth.json`):
```json
{
    "plugin": {
        "master_separator": "[\"c29kaXVt\",\"kFwth1AR42Jsb4oDXdh+sojFa5PnUBHQ\",\"n9p2bS+c+wuNwipND8X/0nOHLg==\"]",
        "master_user": "[\"c29kaXVt\",\"BI19q7z2zGdJtQDZaFwjSZFiqQ0Kl59v\",\"PRgMyFmrZ7b1Pez8YYXNAFEvmknXZ7lMi8aYISB6\"]",
        "master_password": "[\"c29kaXVt\",\"SRLH/Jjwar9gyVyrMeyzmsDFNzCLIwzd\",\"Qm0LIE2MJVNa+JFjqGg7DW3LQOZ4CYPfawkyvNEOvvA918WA\"]",
        "header_name": "[\"c29kaXVt\",\"SuaOjle9ft1W5VgANwv3Lrfh3HyTzETr\",\"tzSY4ANC9gK/REWVybVNwsnI/tX5i7f7Y08MWXou\"]",
        "check_proxy": false,
        "proxy_ip": "[\"c29kaXVt\",\"J4/D1h8aQOOJPXddw6TUg/CU4vWoCRsD\",\"4xG1K04t0X5k9F2/Ml56IbZ5KTcyxhshN3Lyeajiwo0=\"]",
        "auto_login": true
    }
}
```

Valores descriptografados correspondentes:
- `master_separator`: `*`
- `master_user`: `snappymaster`
- `master_password`: `Snappy@Master2026!`
- `header_name`: `Remote-Email`
- `check_proxy`: `false` (rede Docker interna já isolada e confiável)
- `auto_login`: `true`

#### Ativação no `application.ini`:
No arquivo `/var/lib/snappymail/_data_/_default_/configs/application.ini`:
```ini
[plugins]
enable = On
enabled_list = "proxy-auth"
```

---

### Passo 4: Integração com o Caddy Proxy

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

---

### Passo 5: Fechamento de Porta Exposta (Hardening)

A porta `8880:8888` exposta no host para o container `webmail` foi removida do `compose.yml`. Todo o tráfego deve obrigatoriamente transitar pelo Caddy com autenticação do Authelia.

---

### Passo 6: Script de Automação e Recuperação

Criado o script utilitário `/home/lumen/stacks/mail/scripts/configure-proxyauth-plugin.sh` para regerar a criptografia e reconfigurar o plugin instantaneamente caso o volume seja reinicializado.
