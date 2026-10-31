# Especificação Técnica: Refinamento de Layout e Blindagem Regulatória do Template Pericial

- **Ticket**: [#57](https://gambi.2lp.in/lumen/baquara-infra/issues/57)
- **Status**: Concluído / Implementado
- **Data**: 2026-10-31
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
Após testes práticos de renderização de e-mails enviados pelo domínio `lumenlohn.com.br`, foram identificadas oportunidades de melhoria ergonômica, estética e de conformidade normativa:
1. Ocorrência tripla do nome da titular (cabeçalho, assinatura e rodapé).
2. Subtítulo do cabeçalho excessivamente longo, gerando quebras artificiais de linha e desalinhamento visual com a pílula do site.
3. Duplicação de escopo no rodapé (`Perícia...`) que já se encontra destacado na barra superior.
4. Necessidade de estrita blindagem regulatória quanto ao Estatuto da Advocacia e da OAB (Lei Federal nº 8.906/1994, art. 1º, II), assegurando que todas as referências processuais explicitem a natureza técnica/pericial das atividades (CPC, arts. 156 e 465), sem qualquer termo que possa ser confundido com consultoria jurídica privativa.

---

## 2. Contrato Técnico e Invariantes

### 2.1 Cabeçalho
- Mantém: `PERÍCIA • COMPLIANCE • CONTRATOS • MEDIAÇÃO DE TI`.
- Mantém: **Lumen Müller Lohn Freitas**.
- Novo Subtítulo: `Assistência Técnica Judicial & Auditoria Pericial de TI` (curto, sóbrio, objetivo e sem quebras forçadas).
- Pílula textual: `lumenlohn.com.br ↗`.

### 2.2 Assinatura
- Mantém a qualificação acadêmica e técnica:
  - `Bacharela em Direito • Especialista em Redes de Computadores`.
  - Dados de contato direto: `pericia@lumenlohn.com.br` e `(48) 99812-0812`.
- Suprime a repetição da linha de atuação processual para evitar redundância com o cabeçalho.

### 2.3 Rodapé
- Suprime o nome da titular e os rótulos de escopo já presentes no topo.
- Estruturação em 3 linhas orgânicas e legíveis:
  1. `Atendimento a advogados, departamentos jurídicos e magistrados`
  2. `Grande Florianópolis/SC e atuação remota em todo o território nacional`
  3. `Comunicação restrita e confidencial resguardada pelo sigilo profissional.`

---

## 3. Critérios de Aceite e Verificação Automatizada
- [x] O teste `tests/mail/test_papeli_lumenlohn_template.sh`:
  - [x] Valida a presença do novo subtítulo `Assistência Técnica Judicial & Auditoria Pericial de TI`.
  - [x] Valida a presença de `Grande Florianópolis/SC e atuação remota em todo o território nacional`.
  - [x] Valida que o nome da titular não ocorre no rodapé (`footer-card`).
  - [x] Valida a ausência de imagens externas e emojis.
