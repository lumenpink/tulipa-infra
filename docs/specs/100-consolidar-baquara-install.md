# Especificação Técnica — Ticket #100: Consolidação Final de `baquara-install` e `scripts`

- **Ticket:** [#100](https://gambi.2lp.in/lumen/tulipa-infra/issues/100)
- **Branch:** `feat/100-consolidar-fix-3-nvim-e-cleaner-de-baquara-install`
- **Norma:** GOST v3.0 / Lilya 2.2.0 (DD-TDD)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Após a auditoria de `baquara-install` e `scripts` contra a árvore canônica do `tulipa-infra`:
1. O repositório `scripts` já havia sido consolidado pelo Ticket #75 (`docs/specs/75-auditar-e-incorporar-utilitarios-do-repo-scripts-e-arquivar-repositorio.md`) e removido do disco local, restando apenas espelhos remotos na Gambi e no Codeberg.
2. O repositório `baquara-install` ainda carregava três frentes pendentes em relação à `main` do `tulipa-infra`:
   - **`fix/3` (`libspa-0.2-bluetooth`):** inclusão do plugin BlueZ SPA do PipeWire nas dependências base de `obizero/install_tulipa.sh`, evitando desconexão imediata de dispositivos Bluetooth A2DP/HFP no Debian 13 (Trixie).
   - **`#2` (`nvim` resiliente para Ollama):** configuração de `notify = false`, `throttle = 1500`, `debounce = 500`, `request_timeout = 15` e `name = "Ollama"` em `installers/client/common/configs/nvim/init.lua`.
   - **`baquara-cleaner.sh` (`#4` / `fix/baquara-cleaner-user-execution`):** incorporação definitiva de `scripts/baquara-cleaner.sh` e `tests/infra/test_baquara_cleaner.sh` na `main` do `tulipa-infra`.

---

## 2. Árvore de Decisão e Alternativas Descartadas (Para a Natasha)

- **Opção A (Descartada) — Manter `baquara-install` como repositório paralelo para estação/instalação:**
  - *Motivo do descarte:* gera divergência contínua com `tulipa-infra` (`obizero/install_tulipa.sh` e `installers/client/`), contrariando o plano de consolidação da spec `11-installer-tree-evaluation.md`.
- **Opção B (Descartada) — Descartar `baquara-install` sem auditar os commits divergentes:**
  - *Motivo do descarte:* perderia a dependência `libspa-0.2-bluetooth` da branch `fix/3`, os parâmetros de resiliência do `minuet-ai.nvim` e a rotina `baquara-cleaner.sh` da branch local `fix/baquara-cleaner-user-execution`.
- **Opção C (Escolhida) — Consolidar os três itens em `tulipa-infra` com testes de contrato e descomissionar `baquara-install` e os remotos restantes de `scripts`:**
  - *Motivo:* preserva 100% do comportamento testado em um único repositório canônico e elimina duplicidade de fontes de verdade.

---

## 3. Critérios de Aceite

1. `obizero/install_tulipa.sh` inclui `libspa-0.2-bluetooth` nas dependências base APT e passa em `tests/infra/test_audio_bluetooth.sh`.
2. `installers/client/common/configs/nvim/init.lua` inclui `notify = false`, `throttle = 1500`, `debounce = 500`, `request_timeout = 15` e `name = "Ollama"`, passando em `tests/client/test_nvim_config.sh`.
3. `scripts/baquara-cleaner.sh` está presente na `main` e passa em `tests/infra/test_baquara_cleaner.sh`.
4. `cccp check` e os testes de identidade (`test_tulipa_infra_rename.sh`) e vocabulário (`test_vocabulary_sanitization.sh`) passam integralmente.
