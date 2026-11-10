# Especificação Técnica — Ticket #79: Saneamento de Vocabulário de Dominação e Soberania em Prol da Cooperação Horizontal

- **Ticket:** [#79](https://gambi.2lp.in/lumen/baquara-infra/issues/79)
- **Branch:** `docs/79-sanear-vocabulario-de-dominacao-e-soberania-alinhando-a-cooperacao-horizontal`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 9 (Concluído)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O ecossistema adota diretrizes estritas de postura e vocabulário anarquista e colaborativo. É vedado o emprego de termos associados a imperialismo, monarquia, hierarquias de dominação ou regimes de opressão (como *soberano*, *império*, *mestre/escravo*, *autoridade*, *suserano*).

Esses termos devem ser substituídos por designações técnicas exatas e horizontais que descrevam a real função dos componentes arquiteturais:
- O termo "forja soberana" mascara a natureza horizontal de uma forja git auto-hospedada, devendo ser substituído por **"forja independente"** ou **"forja autônoma"**.
- O termo "autoridade de correio" ou "autoritativo" em contextos de infraestrutura de e-mail e DNS interno atribui uma hierarquia de poder desnecessária, devendo ser substituído por **"nó central de correio"** e **"resolvedor DNS interno da malha"**.
- "Gateway de IA Soberana" confere uma carga monárquica à execução local de modelos de inteligência artificial, devendo ser denominado **"Gateway de IA Local e Independente"**.
- "Soberania de armazenamento" deve ser substituído por **"autonomia de armazenamento"**.

---

## 2. Escopo de Alterações e Contratos Técnicos

### 2.1 Configurações de Stacks e Proxies
- **`obizero/stacks/infra/static/caddy/Caddyfile`:**
  - Substituir comentário `# Gateway de IA Soberana` por `# Gateway de IA Local e Independente`.
- **`obizero/stacks/forgejo/custom/public/assets/css/theme-gambi.css`:**
  - Substituir `Forja Soberana gambi.2lp.in` por `Forja Independente gambi.2lp.in`.

### 2.2 Documentação Arquitetural e Topológica
- **`README.md`:**
  - Substituir `Servidor Split-Horizon DNS (dnsmasq) autoritativo da malha` por `resolvedor DNS interno da malha (dnsmasq)`.
  - Substituir `privacidade e soberania do servidor local` por `privacidade e autonomia do servidor local`.
  - Remover menções residuais a Dockge.
- **`obizero/stacks/ai/docs/STACK_AI_GPU_ARQUITETURA.md`:**
  - Substituir ocorrências de `Gateway de IA Soberana` por `Gateway de IA Local e Independente`.
- **Especificações Técnicas Legadas (`docs/specs/*.md`):**
  - Sanear ocorrências de `forja soberana` -> `forja independente`.
  - Sanear ocorrências de `soberania de armazenamento` / `soberania dos dados` -> `autonomia de armazenamento` / `autonomia dos dados`.

### 2.3 Scripts e Asserções de Teste
- **`tests/infra/test_gost_workflows_audit.sh`:**
  - Substituir comentário `Baixar workflows diretamente da forja soberana` por `Baixar workflows diretamente da forja independente`.

---

## 3. Critérios de Aceite e Verificação DD-TDD

- [x] Fase 4 (Red Test): O teste automatizado `tests/infra/test_vocabulary_sanitization.sh` falha ao detectar termos proibidos (`soberan`, `autoritativo` fora de RFC DNS) em manifestos, Caddyfiles, CSS de temas e documentação ativa.
- [x] Fase 5 (Green Implement): Com o saneamento realizado, o teste passa integralmente (`GREEN`).
- [x] Fase 6 (Refactor): Nenhuma quebra de links ou tags é introduzida pelas substituições.
- [x] Fase 7 (Mutation): Mutante que reintroduz termo proibido (ex: `forja soberana` ou `autoridade de correio`) é imediatamente detectado e reprovado pelo teste.
- [x] Fase 8 (Quality Gate): Verificação estrita de sintaxe via `bash -n` e integridade das composições Docker e Caddyfiles.
