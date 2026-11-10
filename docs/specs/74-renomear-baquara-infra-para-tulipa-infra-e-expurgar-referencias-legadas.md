# Especificação Técnica — Ticket #74: Renomeação para tulipa-infra e Saneamento de Referências Legadas

- **Ticket:** [#74](https://gambi.2lp.in/lumen/baquara-infra/issues/74)
- **Branch:** `refactor/74-renomear-baquara-infra-para-tulipa-infra-e-expurgar-referencias-legadas`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 9 (Concluído)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O projeto de infraestrutura do homelab e nós em nuvem (`obizero`, `obione`, `obitwo`) é uma base de orquestração de serviços, redes, VPN, DNS e e-mail. Historicamente, ele compartilhava o nome **Baquara**, gerando conflitos semânticos e sobreposição conceitual com o projeto de inteligência artificial autônoma local.

Para sanar essas ambiguidades e garantir clareza arquitetural (preservando o ambiente para a manutenção futura pela Natasha):
1. O ecossistema de infraestrutura, manifests, automações e instaladores é batizado oficialmente como **`tulipa-infra`**.
2. A nomenclatura **"Baquara"** fica estritamente reservada para o projeto/módulo de IA local (hospedado sob `obizero/stacks/ai/`).
3. Scripts, variáveis de ambiente, arquivos de configuração de host e caminhos canônicos são higienizados para o prefixo `tulipa` (mantendo tolerância retrocompatível para arquivos pré-existentes no host).

---

## 2. Requisitos Técnicos e Contratos

### 2.1 Renomeação de Arquivos e Utilitários
- `baquara_tags.sh` -> `tulipa_tags.sh`:
  - Utilitário CLI renomeado para `tulipa_tags.sh`, atualizando mensagens de ajuda, saída de console e invocação.
- `obizero/install_baquara.sh` -> `obizero/install_tulipa.sh`:
  - Instalador local renomeado para refletir o nome canônico `tulipa`.

### 2.2 Saneamento de Configurações do Host e Credenciais
- Configurações persistentes no nó físico:
  - Migrar `/root/.baquara.conf` para `/root/.tulipa.conf`. O instalador deve checar `/root/.tulipa.conf` prioritariamente, mantendo leitura transparente de `/root/.baquara.conf` caso o novo ainda não exista.
  - Migrar `/root/baquara_credentials.txt` para `/root/tulipa_credentials.txt`.
- Saneamento no `.gitignore`:
  - Ignorar `.tulipa.conf` e `tulipa_credentials.txt` (mantendo os legados protegidos).

### 2.3 Metadados do Repositório e Repositórios Remotos
- `.cccprc`:
  - `codeberg_repo = tulipa-infra`
  - `backup_repo = tulipa-infra`
- Scripts de sistema com caminhos estáticos:
  - `scripts/hd-automount-recovery.sh`, `scripts/media-manager`, `scripts/media-watchdog.sh`:
    - Adotar `/home/lumen/src/tulipa-infra` como caminho preferencial, com fallback resiliente para `/home/lumen/src/baquara-infra`.

### 2.4 Identidade Visual e Painéis
- `obizero/stacks/infra/static/homepage/`:
  - `settings.yaml`: `title: Tulipa Homelab Dashboard`.
  - `services.yaml`: `- 🏠 Tulipa (Homelab Local):`.
- `obizero/stacks/media/static/caddy/www/index.html`:
  - `Tulipa Media Center`.
- `site/index.html`:
  - Atualizar títulos e menções institucionais de infraestrutura para `tulipa-infra`.
- `README.md`:
  - Renomear o título principal para `🌷 Tulipa: Homelab in a Box & Infraestrutura de Nós`.
  - Esclarecer no início a distinção canônica: **Tulipa** é a infraestrutura; **Baquara** é o módulo de IA autônoma local.

---

## 3. Critérios de Aceite e Verificação DD-TDD

- [x] Fase 4 (Red Test): O teste `tests/infra/test_tulipa_infra_rename.sh` falha ao detectar ausência de `tulipa_tags.sh`, presença de referências ativas a `baquara-infra` no `.cccprc`, ou falta de suporte aos novos caminhos `.tulipa.conf`.
- [x] Fase 5 (Green Implement): Todas as renomeações e atualizações de caminhos são aplicadas, fazendo a suíte passar 100% GREEN.
- [x] Fase 6 (Refactor): Os scripts preservam retrocompatibilidade caso scripts antigos chamem caminhos anteriores.
- [x] Fase 7 (Mutation): Mutante revertendo `.cccprc` ou removendo `tulipa_tags.sh` é imediatamente capturado e reprovado pelo teste.
- [x] Fase 8 (Quality Gate): Validação de todos os scripts e integridade dos testes de infraestrutura.
