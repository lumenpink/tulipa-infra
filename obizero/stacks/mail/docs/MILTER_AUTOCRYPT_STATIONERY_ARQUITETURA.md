# Arquitetura e Implementação: Milters Papéli & Ishcondidim no Postfix

Este documento descreve detalhadamente a arquitetura, o diagnóstico de falhas de protocolo Milter e a implementação das soluções para a integração do **Papéli** (Papel de carta MJML e assinaturas corporativas) e **Ishcondidim** (Autocrypt Nível 1 e criptografia OpenPGP/MIME) na infraestrutura de e-mail do ecossistema Baquara (`obizero`).

---

## 1. Visão Geral da Arquitetura

O cluster de e-mail opera utilizando o contêiner `mailserver` (Docker Mailserver - Postfix + Dovecot 2.4) conectado via rede bridge interna Docker (`mail_net`) aos seguintes serviços complementares:

```
                          [ Cliente / Webmail SnappyMail ]
                                         │
                                   SMTP Porta 25
                                         ▼
                             [ Postfix smtpd / cleanup ]
                                         │
                 ┌───────────────────────┴───────────────────────┐
                 ▼ (Porta 8899)                                  ▼ (Porta 8898)
       [ mail_papeli ]                                 [ mail_ishcondidim ]
  (Papel de carta MJML,                           (Autocrypt L1, Criptografia
  Sanitização & Assinatura)                        Oportunística & Anti-Spoofing)
                 │                                               │
                 └───────────────────────┬───────────────────────┘
                                         ▼
                            [ Amavis Content Filter ]
                                 (Porta 10024)
                                         ▼
                               [ Dovecot 2.4 LMTP ]
                                         ▼
                              [ Maildir Armazenamento ]
                                 (/var/mail-data/...)
```

### Serviços e Portas
* **`mailserver`**: Postfix SMTP (25, 465, 587) + Dovecot IMAP (143, 993) e LMTP interno.
* **`mail_papeli`**: `inet:papeli:8899` — Interceptador Milter para injeção de templates MJML e gestão de assinaturas longas e curtas.
* **`mail_ishcondidim`**: `inet:ishcondidim:8898` — Interceptador Milter para Autocrypt L1, geração de pares de chaves OpenPGP Ed25519/Cv25519 e decifragem/cifragem server-side com palavra de segurança (`Mafagaf0s`).
* **`webmail`**: SnappyMail integrado via SSO transparente (Authelia + Dovecot Master User `snappymaster`).

---

## 2. Diagnóstico das Falhas e Análise de Causa Raiz

Durante a validação inicial do fluxo de saída, observou-se que os e-mails eram entregues intactos na caixa postal, sem os cabeçalhos do Autocrypt e sem o HTML estilizado do Papéli, apesar de os logs dos filtros indicarem processamento com sucesso.

### 2.1 Causa Raiz 1: Dessincronização pelo comando `SMFIC_MACRO` ('D')
* **Mecanismo do Protocolo Sendmail Milter**: O Postfix envia comandos informativos de macros (`SMFIC_MACRO`, byte `'D'`) antes de transições de eventos (`SMFIC_CONNECT`, `SMFIC_HELO`, `SMFIC_MAIL`, `SMFIC_RCPT`, `SMFIC_EOH`, `SMFIC_BODYEOB`).
* **Regra de Ouro**: A especificação formal da API Milter estipula expressamente que o filtro **não deve enviar resposta a `SMFIC_MACRO`** (é uma notificação unidirecional do MTA).
* **O Problema**: Em versões anteriores dos filtros Rust, o bloco `match cmd` não tratava `SMFIC_MACRO`, caindo no braço coringa `_ => send_simple_response(&mut stream, SMFIS_CONTINUE)`.
* **Consequência**:
  1. Imediatamente antes de chamar `SMFIC_BODYEOB` (`'E'`), o Postfix enviava `SMFIC_MACRO` (`'D'`).
  2. O Milter respondia com `SMFIS_CONTINUE` ao macro `'D'`.
  3. O Postfix disparava `'E'` e lia imediatamente da stream TCP.
  4. O Postfix lia o `SMFIS_CONTINUE` (que fora enviado para o macro) e assumia: *"O Milter finalizou a mensagem sem solicitar alterações!"*.
  5. Quando o Milter concluía a renderização/criptografia e transmitia `SMFIR_REPLBODY` ou `SMFIR_ADDHEADER`, o Postfix já havia avançado e os comandos eram ignorados.

### 2.2 Causa Raiz 2: Wire format de `SMFIR_REPLBODY` ('b') vs `SMFIR_CHGHEADER` ('m')
* **Semântica do `SMFIR_REPLBODY`**: O comando `SMFIR_REPLBODY` substitui **estritamente o corpo** da mensagem na fila do Postfix (os bytes subsequentes à linha em branco delimitadora `\r\n\r\n`). Ele **não** substitui os cabeçalhos RFC 822 da mensagem.
* **O Problema**: A biblioteca `mail-builder` gerava o e-mail completo (cabeçalhos + corpo). Transmitir esse e-mail na íntegra para o `SMFIR_REPLBODY` causaria duplicação de cabeçalhos dentro do corpo de texto e manteria o cabeçalho original `Content-Type: text/plain` do remetente.
* **Conflito RFC 2046**: A RFC 2046 proíbe mensagens `multipart/*` de possuírem `Content-Transfer-Encoding` de nível raiz diferente de `7bit`, `8bit` ou `binary`. Como clientes podem enviar e-mails simples com `Content-Transfer-Encoding: base64`, a alteração para `multipart/alternative` requer a remoção do `Content-Transfer-Encoding` do nível raiz.

---

## 3. Soluções Implementadas

### 3.1 Correção do Handshake e Fluxo de Comandos Milter
Foram adicionadas constantes e controles estritos de fluxo em `papeli/src/milter.rs` e `ishcondidim/src/milter.rs`:

```rust
pub const SMFIC_OPTNEG: u8 = b'O';
pub const SMFIC_MACRO: u8 = b'D';
pub const SMFIC_CONNECT: u8 = b'C';
pub const SMFIC_HELO: u8 = b'H';
pub const SMFIC_MAIL: u8 = b'M';
pub const SMFIC_RCPT: u8 = b'R';
pub const SMFIC_DATA: u8 = b'T';
pub const SMFIC_HEADER: u8 = b'L';
pub const SMFIC_EOH: u8 = b'N';
pub const SMFIC_BODY: u8 = b'B';
pub const SMFIC_BODYEOB: u8 = b'E';
pub const SMFIC_ABORT: u8 = b'A';
pub const SMFIC_QUIT: u8 = b'Q';
pub const SMFIC_QUIT_NC: u8 = b'K';
pub const SMFIC_UNKNOWN: u8 = b'U';

pub const SMFIS_CONTINUE: u8 = b'c';
pub const SMFIR_REPLBODY: u8 = b'b';
pub const SMFIR_CHGHEADER: u8 = b'm';
pub const SMFIR_ADDHEADER: u8 = b'h';
```

No loop de leitura da conexão:
* `SMFIC_MACRO`: O pacote é consumido e **nenhuma resposta** é enviada.
* `SMFIC_DATA` e `SMFIC_UNKNOWN`: Respondidos com `SMFIS_CONTINUE`.
* `SMFIC_ABORT`: Limpeza de buffers internos sem resposta.
* `SMFIC_QUIT` / `SMFIC_QUIT_NC`: Encerramento gracioso do loop da conexão.

### 3.2 Separação de Cabeçalhos e Corpo da Mensagem
Implementadas as funções auxiliares `split_headers_body` e `extract_header_value` para manipular o payload de forma limpa:

1. **Separação na Quebra de Cabeçalho**:
   ```rust
   pub fn split_headers_body(raw: &[u8]) -> (&[u8], &[u8]) {
       if let Some(pos) = raw.windows(4).position(|w| w == b"\r\n\r\n") {
           (&raw[..pos], &raw[pos + 4..])
       } else if let Some(pos) = raw.windows(2).position(|w| w == b"\n\n") {
           (&raw[..pos], &raw[pos + 2..])
       } else {
           (b"", raw)
       }
   }
   ```
2. **Atualização de Cabeçalhos no Postfix (`SMFIR_CHGHEADER`)**:
   - `index: 1`, `name: "Content-Type"`, `value: ctype` (atualiza para o novo boundary gerado pelo `mail-builder`).
   - `index: 1`, `name: "MIME-Version"`, `value: "1.0"`.
   - `index: 1`, `name: "Content-Transfer-Encoding"`, `value: ""` (no Milter, valor vazio exclui o cabeçalho no Postfix via `cleanup_del_header`).
3. **Injeção do Novo Corpo (`SMFIR_REPLBODY`)**:
   - Envio em blocos de até 65.000 bytes contendo exclusivamente o payload multipart.
4. **Injeção de Cabeçalho Autocrypt no Ishcondidim (`SMFIR_ADDHEADER`)**:
   - Formato de pacote `b'h' + name + '\0' + value + '\0'`.
   - Injeta `Autocrypt: addr=...; prefer-encrypt=mutual; keydata=...`.

---

## 4. Procedimentos de Validação e Testes

### 4.1 Testes Automatizados Locais
Ambos os projetos possuem suítes de testes cobrindo testes unitários, testes de parsing MIME, fixtures de clientes reais (Thunderbird, iOS Mail, Outlook, Gmail) e simulação de socket TCP/UNIX:

* **Papéli**: 30 testes passando (`cargo test`).
* **Ishcondidim**: 15 testes passando (`cargo test`).

### 4.2 Verificação em Produção (Ponta a Ponta)
Um e-mail enviado de `hi@lumen.pink` para `hi@lumen.pink` através da porta 25 interna gerou o arquivo final entregue no Maildir do usuário (`/var/mail-data/lumen.pink/hi/new/`):

* **Tamanho**: 7.248 bytes (enriquecido a partir de um original de 385 bytes).
* **Cabeçalhos Verificados**:
  * `Content-Type: multipart/alternative; boundary="18d9e86af61611da_ab88094283a2f164_56d1e07712075291"`
  * `MIME-Version: 1.0`
  * `Autocrypt: addr=hi@lumen.pink; prefer-encrypt=mutual; keydata=xjMEarw...`
  * `Content-Transfer-Encoding` ausente no nível raiz.
* **Corpo da Mensagem**:
  * Parte `text/plain` com assinatura demarcada (`<!--papeli:sig:start:long-->`).
  * Parte `text/html` com marcação responsiva MJML completa.

---

## 5. Manutenção e Comandos Úteis

### Compilar e Atualizar Binários nos Contêineres
```bash
# Papéli
cd /home/lumen/src/papeli
cargo build --release
cp target/release/papeli /home/lumen/stacks/mail/docker/papeli/papeli

# Ishcondidim
cd /home/lumen/src/ishcondidim
cargo build --release
cp target/release/ishcondidim /home/lumen/stacks/mail/docker/ishcondidim/ishcondidim

# Reiniciar os contêineres na stack
cd /home/lumen/stacks/mail
docker compose up -d --build --force-recreate papeli ishcondidim
```

### Inspecionar Logs em Tempo Real
```bash
# Ver execução do Papéli
docker logs -f mail_papeli

# Ver execução do Ishcondidim
docker logs -f mail_ishcondidim

# Ver interação do Postfix com os Milters
docker logs -f mailserver | grep -E "milter8|cleanup_milter"
```
