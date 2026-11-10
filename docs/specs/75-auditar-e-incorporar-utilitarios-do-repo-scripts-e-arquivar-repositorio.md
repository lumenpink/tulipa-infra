# Especificação Técnica — Ticket #75: Auditoria, Incorporação de Utilitários de `scripts` e Arquivamento do Repositório

- **Ticket:** [#75](https://gambi.2lp.in/lumen/baquara-infra/issues/75)
- **Branch:** `feat/75-auditar-e-incorporar-utilitarios-do-repo-scripts-e-arquivar-repositorio`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 9 (Concluído)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O repositório isolado `scripts` (`/home/lumen/src/scripts`), originalmente criado para acomodar scripts avulsos, apresentava fragmentação de automações do ecossistema, incluindo utilitários valiosos de infraestrutura de correio e rede misturados com scripts obsoletos ou redundantes.

Para unificar a governança em `tulipa-infra` (garantindo clareza e manutenção simples pela Natasha):
1. Os utilitários reutilizáveis de produção são auditados e incorporados à árvore canônica do `tulipa-infra`.
2. Scripts obsoletos (`media_manager.sh` legado, `install_baquara.sh` obsoleto, `catalog.py` legado substituído pelo `cccp repo`) são descartados.
3. O repositório `scripts` é arquivado no forge remoto (`gambi.2lp.in`), desregistrado do catálogo local do CCCP (`cccp repo remove scripts`) e purgado do disco local (`/home/lumen/src/scripts`).

---

## 2. Inventário de Auditoria e Destino dos Utilitários

| Arquivo em `scripts/` | Diagnóstico de Auditoria | Ação no `tulipa-infra` |
| :--- | :--- | :--- |
| `gmail_migrator.py` | Migrador IMAP RFC 3501 para o servidor Dovecot local do cluster. | Incorporado em `obizero/stacks/mail/tools/gmail_migrator.py`. |
| `install-dnsclient.sh` | Configuração de DNS resolver e proteção de interface Tailscale contra sobrescrita pelo NetworkManager. | Incorporado em `scripts/install-dnsclient.sh`. |
| `lagrange_amfora_installer.sh` | Compilador e instalador padrão Unix Ports para clientes de protocolos leves Gemini e Gopher. | Incorporado em `scripts/lagrange_amfora_installer.sh`. |
| `manter_tela.sh` | Utilitário X11/DPMS para impedir suspensão de tela. | Incorporado em `scripts/manter_tela.sh`. |
| `media_manager.sh` | Cópia desatualizada e divergente da rotina de discos. | **Descartado** (o canônico é `scripts/media-manager`). |
| `install_baquara.sh` | Versão obsoleta de instalação do homelab. | **Descartado** (o canônico é `obizero/install_tulipa.sh`). |
| `catalog.py` | Gerenciador arcaico com tokens estáticos. | **Descartado** (substituído integralmente pelo `cccp repo`). |
| `pss`, `run_import_gmail` | Arquivo contendo senha de app efêmera e wrapper. | **Descartado** (credenciais agora operam via variáveis de ambiente). |
| `ss.sh` | Script carinhoso ("Sophia é linda!"). | Preservado em `scripts/sophia.sh`. |

---

## 3. Ações de Ciclo de Vida do Repositório `scripts`

1. **Incorporação e Testes no `tulipa-infra`:**
   - Adicionar os scripts selecionados com permissão `+x` e cabeçalhos saneados em conformidade com o vocabulário autônomo.
   - Criar teste automatizado `tests/infra/test_scripts_consolidation.sh` garantindo a presença, executabilidade e sintaxe dos novos utilitários.
2. **Remoção do Catálogo do CCCP:**
   - Executar `cccp repo remove scripts` para eliminar o repositório da lista de workspaces ativos do GOST.
3. **Arquivamento na Forja e Remoção do Disco:**
   - Arquivar o repositório remoto via API da forja `gambi.2lp.in` (`POST /api/v1/repos/lumen/scripts` com `archived: true`).
   - Purgar o clone local `/home/lumen/src/scripts`.

---

## 4. Critérios de Aceite e Verificação DD-TDD

- [x] Fase 4 (Red Test): O teste `tests/infra/test_scripts_consolidation.sh` falha ao detectar ausência de `gmail_migrator.py`, `install-dnsclient.sh` ou `lagrange_amfora_installer.sh`.
- [x] Fase 5 (Green Implement): Com os arquivos incorporados e com permissão de execução, o teste passa integralmente (`GREEN`).
- [x] Fase 6 (Refactor): Os scripts passam na verificação estrita de sintaxe (`bash -n` e `python3 -m py_compile`).
- [x] Fase 7 (Mutation): Mutante simulando script corrompido ou ausente é imediatamente reprovado pelo teste.
- [x] Fase 8 (Quality Gate): Validação de toda a suíte de infraestrutura.
- [x] Fase 9 (Finish): Remoção do catálogo do CCCP, arquivamento na forja e expurgo local de `/home/lumen/src/scripts`.
