# Especificação Técnica: Unificação do Rótulo Superior com Contratos de TI

- **Ticket**: [#58](https://gambi.2lp.in/lumen/baquara-infra/issues/58)
- **Status**: Concluído / Implementado
- **Data**: 2026-10-31
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
Para harmonizar de forma absoluta a identidade visual corporativa do e-mail pericial com o site https://lumenlohn.com.br e reforçar a blindagem regulatória OAB (Lei 8.906/94, art. 1º, II), o rótulo superior do template `lumenlohn.mjml` é qualificado formalmente como `PERÍCIA • COMPLIANCE • CONTRATOS DE TI • MEDIAÇÃO`.

---

## 2. Contrato Técnico e Invariantes
- No cabeçalho de `lumenlohn.mjml`:
  - `PERÍCIA • COMPLIANCE • CONTRATOS DE TI • MEDIAÇÃO`

---

## 3. Critérios de Aceite e Verificação Automatizada
- [x] O teste `tests/mail/test_papeli_lumenlohn_template.sh`:
  - [x] Valida a presença de `PERÍCIA • COMPLIANCE • CONTRATOS DE TI • MEDIAÇÃO`.
