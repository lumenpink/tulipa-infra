# Especificação Técnica: Integração de Template Fixo Hackawaii no Papéli

- **Ticket**: [#40](https://gambi.2lp.in/lumen/baquara-infra/issues/40)
- **Status**: Especificado / Em Implementação
- **Data**: 2026-10-24
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
O serviço de estilização de e-mails corporativos **Papéli** roda como filtro Milter integrado ao Postfix em `obizero` (`stacks/mail`).
Anteriormente, o Papéli operava com `template_strategy = "random"`, sorteando dinamicamente temas vintage dos anos 80 para cada mensagem despachada.

Para unificar a identidade visual do homelab com o tema customizado `hackawaii.mjml`, foi desenvolvido um novo template de papel de carta. Esta especificação formaliza a integração permanente do template `hackawaii.mjml` e a configuração do Papéli para adotá-lo como tema exclusivo (modo `static`).

---

## 2. Contrato Técnico e Invariantes

### 2.1 Template MJML no Diretório de Templates
- Localização no repositório: `obizero/stacks/mail/static/papeli/templates/hackawaii.mjml`
- Montagem no container: `/etc/papeli/templates/hackawaii.mjml` (via volume read-only no Compose)
- Invariantes:
  - O arquivo deve existir com codificação UTF-8 válida e sintaxe MJML.
  - O corpo do template deve conter os pontos de injeção `{{content}}` / `{{header_title}}` esperados pelo engine do Papéli.

### 2.2 Configuração do Papéli (`papeli.toml`)
- Localização no repositório: `obizero/stacks/mail/static/papeli/papeli.toml`
- Montagem no container: `/etc/papeli/papeli.toml:ro`
- Invariantes:
  - `[default]` deve definir:
    - `template_strategy = "static"`
    - `template_html = "hackawaii.mjml"`
    - `template_pool = ["hackawaii.mjml"]`
  - Os blocos de domínio (`domains."lumen.pink"`, `domains."lohn.in"`, `domains."2lp.in"`, `domains."whostyles.org"`) devem utilizar a mesma estratégia estática ou herdar do bloco default.

---

## 3. Critérios de Aceite e Verificação Automatizada
- [ ] Teste em `tests/mail/test_papeli_hackawaii_template.sh`:
  - Valida a existência física de `hackawaii.mjml`.
  - Valida que `papeli.toml` possui `template_strategy = "static"`.
  - Valida que `template_html = "hackawaii.mjml"` está configurado.
  - Valida que não há referências remanescentes a nomes incorretos (ex.: `hackawii.mjml`).
