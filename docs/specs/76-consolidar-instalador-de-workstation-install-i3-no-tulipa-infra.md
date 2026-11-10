# Especificação Técnica — Ticket #76: Consolidação do Instalador de Workstation (`install_i3`) no `tulipa-infra`

- **Ticket:** [#76](https://gambi.2lp.in/lumen/baquara-infra/issues/76)
- **Branch:** `feat/76-consolidar-instalador-de-workstation-install-i3-no-tulipa-infra`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 9 (Concluído)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O provisionamento de estações de trabalho Debian e ambientes móveis Android/Termux residia isolado no repositório `install_i3` (`/home/lumen/src/install_i3`). Conforme mapeado na Spec #11, mais de 80% dos dotfiles, scripts de produtividade, gerenciamento de correio via terminal (aerc) e ferramentas CLI são universais e compartilhados entre PC e tablet.

Para unificar todo o ciclo de vida e automação da infraestrutura em um único repositório (`tulipa-infra`):
1. A suíte de provisionamento é consolidada sob a taxonomia modular `installers/client/` em 3 trilhas: `common/`, `debian/` e `termux/`.
2. O provisionador mestre `installers/client/install.sh` e o detector de ambiente `installers/client/env_detect.sh` garantem idempotência e seleção automática do ambiente.
3. O repositório legado `install_i3` é desregistrado do catálogo do CCCP (`cccp repo remove install_i3`), arquivado na forja `gambi.2lp.in` e purgado do disco local (`/home/lumen/src/install_i3`).

---

## 2. Taxonomia e Estrutura Modular Canônica

A árvore sob `installers/client/` adota a seguinte organização:

```text
installers/client/
├── install.sh                  # Orquestrador mestre: detecta ambiente e executa common + debian/termux
├── env_detect.sh               # Detecção de runtime (Debian Desktop vs Termux Android)
├── common/                     # TRILHA 1: Dotfiles e utilitários universais
│   ├── configs/                # nvim/, yazi.toml, aerc, lazygit, tmux/byobu
│   ├── scripts/                # sync_mail.sh, toggle_scratchpad.sh, etc.
│   └── docs/                   # Cheat sheets de neovim, lazygit, aerc, i3wm
├── debian/                     # TRILHA 2: Estação de Trabalho Debian
│   ├── configs/                # i3_config, i3blocks.conf, Xresources, xinitrc, systemd/
│   ├── st-flexipatch/          # Terminal st personalizado e patches
│   └── scripts/                # adjust_redshift.sh, fix_display.sh, etc.
└── termux/                     # TRILHA 3: Dispositivo Móvel / Tablet
    ├── configs/                # Xresources_tablet, i3blocks_tablet.conf
    └── scripts/                # termux_start_x11.sh, termux_start_nomachine.sh, etc.
```

---

## 3. Critérios de Aceite e Verificação DD-TDD

- [x] Fase 4 (Red Test): O teste `tests/client/test_workstation_installer.sh` falha ao detectar ausência de `installers/client/install.sh`, `installers/client/env_detect.sh` ou da estrutura modular de 3 trilhas.
- [x] Fase 5 (Green Implement): Com a árvore consolidada, o script orquestrador e a sintaxe de todos os scripts bash/lua/python validados, o teste passa integralmente (`GREEN`).
- [x] Fase 6 (Refactor): Permissões `+x` e caminhos de importação são checados e unificados.
- [x] Fase 7 (Mutation): Mutante simulando ausência de módulo ou falha na detecção de runtime é imediatamente reprovado pelo teste.
- [x] Fase 8 (Quality Gate): Validação de toda a suíte de clientes e infraestrutura.
- [x] Fase 9 (Finish): Remoção do catálogo do CCCP, arquivamento na forja e expurgo local de `/home/lumen/src/install_i3`.
