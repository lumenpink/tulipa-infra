# Especificação Técnica: Avaliação da Árvore Canônica de Instaladores e Unificação do Setup

- **Ticket**: [#11](https://github.com/lumenpink/baquara/issues/11)
- **Status**: Concluído / Validado
- **Data**: 2026-10-16
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Atualmente, as rotinas de provisionamento, configuração e automação de máquinas no ecossistema Baquara estão fragmentadas entre quatro repositórios/diretórios locais:
1. `baquara-infra`: Fonte de verdade operacional dos 3 nós do cluster (`obizero`, `obione`, `obitwo`), contendo manifestos de produção e instaladores de infraestrutura em `shared/`.
2. `baquara-install`: Clone local legado apontando para o mesmo remote GitHub (`lumenpink/baquara.git`), mas divergente desde 14/10/2026, com 8 commits locais não enviados contendo a rotina `baquara-cleaner.sh`.
3. `install_i3`: Instalador de ambiente pessoal (Workstation) para Debian (Desktop/Laptop) e Termux (Tablet/Android), gerenciado no TildeGit (`git@tildegit.org:lumen/install_i3.git`).
4. `scripts`: Repositório heterogêneo de utilitários isolados (`catalog.py`, `install-dnsclient.sh`, instalador de office, `gmail_migrator.py`) no Codeberg.

Essa dispersão gera dívida técnica, código duplicado (como 3 versões de `install_docker.sh`), dificuldades de auditoria nas normas GOST e risco de divergência de configurações entre hosts.

Esta especificação define o diagnóstico completo, a taxonomia da árvore unificada e o roadmap de consolidação.

---

## 2. Diagnóstico e Matriz de Interseções

### 2.1 Análise de Duplicações de Código
| Componente / Script | `baquara-infra` | `baquara-install` | `install_i3` | `scripts` | Status / Ação Recomendada |
| :--- | :---: | :---: | :---: | :---: | :--- |
| `install_docker.sh` | Presente (`shared/` e raiz) | Presente (`shared/` e raiz) | Ausente | Ausente | Unificar em `installers/shared/docker.sh` |
| `setup_base_oci.sh` | Presente (`shared/`) | Presente (`shared/`) | Ausente | Ausente | Unificar em `installers/server/base_oci.sh` |
| `baquara_tags.sh` | Presente | Presente | Ausente | Ausente | Unificar em `installers/shared/network_tags.sh` |
| `install_baquara.sh` | Presente (`obizero/`) | Presente (`baquara/`) | Ausente | Presente (raiz) | Centralizar sob `installers/server/obizero/` |
| `baquara-cleaner.sh` | Ausente | Presente (não commitado no upstream) | Ausente | Ausente | Resgatar commits e consolidar em `installers/shared/` |
| `env_detect.sh` | Ausente | Ausente | Presente | Ausente | Promover a utilitário canônico de detecção |
| `baquara-sync.sh` | Ausente | Ausente | Presente | Ausente | Integrar como ponte client-server |

### 2.2 O Caso `install_i3` e a Abordagem em 3 Trilhas (Issue #2 TildeGit)
A análise arquitetural do `install_i3/install.sh` revelou que **mais de 80% da pilha é idêntica** entre Desktop (Debian) e Móvel (Termux):
- **Camada Compartilhada (80%)**:
  - Dotfiles TUI/CLI: Neovim (`init.lua`), Lazygit, Yazi, Aerc, Notmuch, Byobu, dircolors.
  - Scripts de produtividade: `secrets_vault.sh`, `baquara-sync.sh`, `toggle_scratchpad.sh`, `unread_mail.sh`.
  - Terminal base: Compilação de código fonte do `st-flexipatch`.
- **Camada Específica de Plataforma (20%)**:
  - **Debian**: Gerenciamento via `apt` (com `sudo`), serviços e timers no `systemd`, `NetworkManager`, controle de suspensão/tampa (`logind`), e isolamento de GPU Intel (mitigação de congelamento de tela Kaby Lake `i915 enable_psr=0`).
  - **Termux**: Gerenciamento via `pkg` (repositórios `x11-repo`, `tur-repo`, ambiente sem `sudo`), inicialização gráfica via `termux-x11`/`nomachine`, ausência de `systemd` (background jobs via shell/cronie) e ajustes de DPI para tela sensível ao toque.

Portanto, uma separação rígida entre "desktop" e "mobile" duplicaria desnecessariamente a base de dotfiles. O modelo canônico deve adotar as **3 trilhas concêntricas**:
1. `common`: Dotfiles e utilitários que rodam de forma idêntica em ambos os ambientes.
2. `debian`: Pacotes apt, serviços systemd e ajustes de hardware PC.
3. `termux`: Pacotes pkg, inicializadores Termux-X11/NoMachine e peculiaridades do Android.

---

## 3. Taxonomia da Árvore Canônica de Instaladores

A governança unificada de instalação deve adotar a seguinte taxonomia modular:

```text
installers/
├── shared/                       # Módulos universais de infraestrutura
│   ├── docker.sh                 # Instalação canônica do Docker Engine e Compose
│   ├── vpn.sh                    # Setup e autorização Tailscale / Headscale
│   ├── cron_cleaner.sh           # Limpeza periódica de disco e containers (resgatado)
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

---

## 4. Plano de Migração e Consolidação

1. **Fase 1: Resgate do `baquara-cleaner` e Descomissionamento de `baquara-install`**:
   - Extrair as alterações dos 8 commits não sincronizados do repositório `baquara-install` (`baquara-cleaner.sh`, testes e spec).
   - Incorporar o script em `baquara-infra` sob a árvore modular.
   - Arquivar formalmente o repositório `baquara-install` para evitar confusões de versionamento.
2. **Fase 2: Estruturação Modular do `client/` em 3 Trilhas**:
   - Manter compatibilidade com os scripts de sincronização `baquara-sync.sh` e o cofre `secrets_vault.sh`.
   - Adotar o fluxo onde qualquer alteração em `client/common/` atualiza simultaneamente a experiência no PC e no Tablet.
3. **Fase 3: Idempotência e Retrocompatibilidade**:
   - Garantir que a execução de qualquer instalador de servidor (`obizero`, `obione`, `obitwo`) seja estritamente idempotente (segura para re-execução em nós em produção).

---

## 5. Critérios de Aceitação e Verificação Automatizada
- [x] Mapeamento comparativo de duplicações documentado na especificação técnica.
- [x] Taxonomia modular em 4 domínios (`shared/`, `server/`, `client/`, `apps/`) formalizada.
- [x] Adoção do modelo de 3 trilhas (`common`, `debian`, `termux`) para o domínio `client/`.
- [x] Plano de resgate do `baquara-cleaner` e aposentadoria de `baquara-install` detalhado.
- [x] Criação de suíte de testes automatizada `tests/arch/test_installer_tree_evaluation.sh` para validar o contrato arquitetural.
- [x] Aprovação de 100% no Quality Gate GOST (`cccp check --strict`).
