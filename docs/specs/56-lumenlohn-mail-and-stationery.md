# Especificação Técnica: Configuração de E-mail e Papel de Carta Pericial para lumenlohn.com.br

- **Ticket**: [#56](https://gambi.2lp.in/lumen/baquara-infra/issues/56)
- **Status**: Concluído / Implementado
- **Data**: 2026-10-31
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
A titular incorporou um novo domínio corporativo destinado a perícias judiciais, compliance e disputas contratuais de TI: `lumenlohn.com.br`.
O recebimento de mensagens deve ser integrado à topologia de correio do cluster Baquara, encaminhando todas as mensagens endereçadas a qualquer caixa do domínio (`@lumenlohn.com.br`) para o endereço centralizador `hi@lumen.pink`.
Além disso, as mensagens despachadas por este domínio devem receber estilização visual institucional sóbria, formal e adequada à leitura por advogados e magistrados, com total aderência à identidade do site https://lumenlohn.com.br, através do filtro Milter Papéli.

---

## 2. Contrato Técnico e Invariantes

### 2.1 Postfix Principal (`obizero`)
- Localização no repositório: `obizero/stacks/mail/static/dms/config/postfix-virtual.cf`
- Localização em produção: `/home/lumen/stacks/mail/static/dms/config/postfix-virtual.cf`
- Invariante:
  - Deve conter a diretiva catch-all: `@lumenlohn.com.br hi@lumen.pink`.

### 2.2 Postfix Relay de Borda (`obione`)
- Localização no repositório: `obione/stacks/mail-relay/.env.example`
- Localização em produção: `/home/ubuntu/stacks/mail-relay/.env`
- Invariante:
  - `RELAY_DOMAINS` deve incluir `lumenlohn.com.br, *.lumenlohn.com.br` para recepção store-and-forward pública na VPS de borda.

### 2.3 Template MJML do Papéli (`lumenlohn.mjml`)
- Localização no repositório: `obizero/stacks/mail/static/papeli/templates/lumenlohn.mjml`
- Localização em produção: `/home/lumen/stacks/mail/static/papeli/templates/lumenlohn.mjml`
- Invariantes:
  - Sintaxe MJML válida (processável pelo engine `mrml`).
  - Totalmente autocontido: zero dependências de imagens externas (`<mj-image>` ou tags `<img>`), evitando bloqueios em clientes de e-mail corporativos como o Microsoft Outlook.
  - Tipografia clássica de alta legibilidade (`system-ui`, `-apple-system`, `Segoe UI`, `Roboto`, `Helvetica`, `Arial`, `sans-serif`) e elementos técnicos em monospace.
  - Zero emojis ou caracteres decorativos informais suscetíveis a falhas de renderização em ambientes legados.
  - Suporte completo a modo claro e modo escuro (`color-scheme: light dark`) com fallbacks em tabelas e gradientes para prevenção de inversões destrutivas no Gmail mobile.
  - Nomenclatura profissional institucional alinhada ao site:
    - Cabeçalho:
      - Rótulo superior: `PERÍCIA • COMPLIANCE • CONTRATOS • MEDIAÇÃO DE TI`
      - Nome: `Lumen Müller Lohn Freitas`
      - Subtítulo: `Bacharela em Direito • Especialista em Redes de Computadores • Consultoria Técnica B2B`
      - Pílula: `lumenlohn.com.br ↗`
    - Corpo:
      - Injeção obrigatória via placeholder `{{ content_html }}` dentro de contêiner isolado (`.md-body`).
    - Assinatura:
      - `Lumen Müller Lohn Freitas`
      - `Bacharela em Direito • Especialista em Redes de Computadores`
      - `Assistência Técnica Judicial & Consultoria Pré-Processual`
      - `E-mail: pericia@lumenlohn.com.br | Contato: (48) 99812-0812`
    - Rodapé:
      - `Lumen Müller Lohn Freitas — Perícia, Compliance e Mediação de TI`
      - `Atendimento direto a advogados, departamentos jurídicos e magistrados • Grande Florianópolis/SC e atuação remota nacional`
      - `Comunicação restrita e confidencial resguardada pelo sigilo profissional.`

### 2.4 Configuração do Papéli (`papeli.toml`)
- Localização no repositório: `obizero/stacks/mail/static/papeli/papeli.toml`
- Localização em produção: `/home/lumen/stacks/mail/static/papeli/papeli.toml`
- Invariante:
  - Adição da seção `[domains."lumenlohn.com.br"]` com:
    - `header_title = "Lumen Müller Lohn Freitas"`
    - `company_name = "Perícia, Compliance e Disputas de TI"`
    - `template_strategy = "static"`
    - `template_html = "lumenlohn.mjml"`
    - `template_pool = ["lumenlohn.mjml"]`
    - `disclaimer = "Comunicação restrita e confidencial resguardada pelo sigilo profissional."`

---

## 3. Critérios de Aceite e Verificação Automatizada
- [x] Teste em `tests/mail/test_papeli_lumenlohn_template.sh`:
  - [x] Valida a existência física de `lumenlohn.mjml`.
  - [x] Valida a presença obrigatória do placeholder `{{ content_html }}`.
  - [x] Valida a ausência de emojis ou imagens externas no template MJML.
  - [x] Valida a configuração `[domains."lumenlohn.com.br"]` em `papeli.toml`.
  - [x] Valida o mapeamento de catch-all `@lumenlohn.com.br hi@lumen.pink` em `postfix-virtual.cf`.
  - [x] Valida o domínio `lumenlohn.com.br` no `.env.example` do mail-relay do `obione`.
