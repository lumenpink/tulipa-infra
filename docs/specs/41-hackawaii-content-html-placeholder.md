# Especificação Técnica: Correção do Placeholder de Conteúdo no Template Hackawaii

- **Ticket**: [#41](https://gambi.2lp.in/lumen/baquara-infra/issues/41)
- **Status**: Especificado / Em Implementação
- **Data**: 2026-10-24
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
No template customizado `hackawaii.mjml` do filtro Milter Papéli (`stacks/mail`), a seção responsável pela renderização do texto e HTML do e-mail utilizava o identificador `{{content}}`.

No entanto, o motor de templates do Papéli utiliza o MiniJinja e constrói o dicionário de variáveis com a chave `content_html` para o corpo renderizado. O uso do identificador não mapeado `{{content}}` provocava a avaliação silenciosa da tag como valor vazio, fazendo com que e-mails enviados através do Papéli chegassem ao destinatário sem o conteúdo textual.

---

## 2. Contrato Técnico e Invariantes

### 2.1 Ponto de Injeção em `hackawaii.mjml`
- Arquivo: `obizero/stacks/mail/static/papeli/templates/hackawaii.mjml`
- Invariantes:
  - O bloco `<div class="md-body">` deve conter estritamente `{{ content_html }}`.
  - O placeholder incorreto `{{content}}` ou `{{ content }}` não deve existir no template.

---

## 3. Critérios de Aceite e Verificação Automatizada
- [ ] Atualização do teste `tests/mail/test_papeli_hackawaii_template.sh`:
  - Assegurar que `hackawaii.mjml` contém a tag `\{\{[[:space:]]*content_html[[:space:]]*\}\}`.
  - Assegurar que `hackawaii.mjml` NÃO contém a tag obsoleta `\{\{[[:space:]]*content[[:space:]]*\}\}`.
- [ ] Suíte de testes de e-mail aprovada sem falhas.
