# Árvore Canônica de Instaladores

Documento permanente consolidado a partir do ticket #11 (repositório de origem `baquara-infra`).

## 1. Taxonomia da Árvore Canônica

A governança unificada de instalação adota quatro domínios modulares:

```text
installers/
├── shared/                       # Módulos universais de infraestrutura
│   ├── docker.sh                 # Instalação canônica do Docker Engine e Compose
│   ├── vpn.sh                    # Setup e autorização Tailscale / Headscale
│   ├── cron_cleaner.sh           # Limpeza periódica de disco e containers
│   └── network_tags.sh           # Gestão de tags de DNS e IPs do homelab
│
├── server/                       # Provisionamento dos nós de infraestrutura
│   ├── base_oci.sh               # Preparação de nós de nuvem (OCI VPS)
│   ├── obizero/                  # Nó local (HDs externos, QuickSync, stacks locais)
│   ├── obione/                   # Borda web pública (Caddy Edge, DNS Split-horizon)
│   └── obitwo/                   # Borda de email e suporte (Postfix Relay, Blog, Cron)
│
├── client/                       # Provisionamento de estações de trabalho (3 Trilhas)
│   ├── common/                   # TRILHA 1 (Ambos): Dotfiles, Neovim, Yazi, Aerc, st, scripts
│   ├── debian/                   # TRILHA 2 (Debian): Apt, systemd, GPU i915, logind, Xorg
│   ├── termux/                   # TRILHA 3 (Termux): Pkg, Termux-X11, NoMachine, sem systemd
│   ├── env_detect.sh             # Detecção automática de runtime
│   └── install.sh                # Ponto de entrada: detecta ambiente -> common + (debian | termux)
│
└── apps/                         # Instaladores de softwares e utilitários pontuais
    ├── dns_client.sh             # Configuração rápida de clientes DNS locais
    ├── gmail_migrator.py         # Utilitário de migração de correio
    └── office.sh                 # Instalador de suítes de escritório (FreeOffice)
```

## 2. Abordagem em 3 Trilhas para Estações de Trabalho (`client/`)

Mais de 80% da pilha de estação de trabalho é idêntica entre Desktop (Debian) e Móvel (Termux):
- **Camada Compartilhada (`common/`)**:
  - Dotfiles TUI/CLI: Neovim (`init.lua`), Lazygit, Yazi, Aerc, Notmuch, Byobu, dircolors.
  - Scripts de produtividade: `secrets_vault.sh`, `baquara-sync.sh`, `toggle_scratchpad.sh`, `unread_mail.sh`.
  - Terminal base: compilação de código-fonte do `st-flexipatch`.
- **Camada Específica de Plataforma**:
  - **Debian (`debian/`)**: gerenciamento via `apt` (com `sudo`), serviços e timers no `systemd`, `NetworkManager`, controle de suspensão/tampa (`logind`) e isolamento de GPU Intel (`i915 enable_psr=0`).
  - **Termux (`termux/`)**: gerenciamento via `pkg` (`x11-repo`, `tur-repo`, sem `sudo`), inicialização gráfica via `termux-x11`/`nomachine`, ausência de `systemd` (background jobs via shell/cronie) e ajustes de DPI.

## 3. Matriz de Consolidação de Origem

| Componente / Script | Origem / Status | Destino Canônico |
| :--- | :--- | :--- |
| `install_docker.sh` | Unificado de `shared/` e raiz | `installers/shared/docker.sh` |
| `setup_base_oci.sh` | Unificado de `shared/` | `installers/server/base_oci.sh` |
| `baquara_tags.sh` | Unificado | `installers/shared/network_tags.sh` |
| `install_baquara.sh` | Centralizado de `obizero/` e `baquara/` | `installers/server/obizero/` |
| `baquara-cleaner.sh` | Resgatado de `baquara-install` | `installers/shared/` |
| `env_detect.sh` | Promovido de `install_i3` | `installers/client/env_detect.sh` |
| `baquara-sync.sh` | Integrado de `install_i3` | `installers/client/common/` |

## 4. Contrato Operacional e Verificação

- A execução de qualquer instalador de servidor (`obizero`, `obione`, `obitwo`) deve ser estritamente idempotente.
- Qualquer alteração em `client/common/` atualiza simultaneamente os ambientes Debian e Termux.
- Verificação automatizada: `tests/arch/test_installer_tree_evaluation.sh` e `tests/client/test_workstation_installer.sh`.
