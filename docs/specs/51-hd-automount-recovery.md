# Especificação: Rotina Resiliente de Automount e Recovery de Discos USB

- **ID do Ticket:** #51
- **Status:** Aprovado
- **Autora:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
Os serviços principais da infraestrutura Baquara (Forgejo, Forgejo Runner, caches do Cargo/sccache, caches do apt e a stack de mídia) operam com persistência alocada no disco externo `/media/hd1` (UUID: `9830CEF930CEDCFE`), mantendo a partição raiz (`/`) do sistema operacional protegida contra exaustão de espaço.
Em caso de instabilidade física do barramento USB ou falha transitória de leitura, o sistema de arquivos NTFS pode acumular inconsistências no journal/MFT, instâncias do driver FUSE (`mount.ntfs-3g`) podem ficar em espera ininterrupta de I/O (`D state`), e tarefas ativas do `forgejo-runner` tornam-se zumbis.
Esta especificação define a rotina canônica `scripts/hd-automount-recovery.sh` para garantir parada limpa, reparo preventivo do sistema de arquivos, sanitização rápida do cache e reinício automático de jobs interrompidos, mantendo 100% dos dados no HD1.

## 2. Requisitos Técnicos
1. **Purga e Desconexão Limpa:**
   - Ao receber evento de desconexão (`disconnect`), além de pausar as stacks dependentes via Docker Compose, deve forçar a eliminação de containers de tarefas do runner (`FORGEJO-ACTIONS-TASK-*`).
   - Deve encerrar instâncias residuais do `mount.ntfs-3g` e efetuar `fusermount -u -z` ou `umount -f -l` no ponto de montagem afetado.
2. **Reparo Preventivo de Sistema de Arquivos (`ntfsfix`):**
   - Antes de efetuar qualquer remontagem de partição NTFS, deve resolver o nó de bloco correspondente ao UUID (`/dev/disk/by-uuid/<UUID>`).
   - Deve executar `/usr/bin/ntfsfix -b -d <DEV_NODE>` para resetar o *dirty flag*, limpar o journal e remover flags espúrias de bad clusters antes da montagem.
3. **Sanitização do Cache (`sccache`):**
   - Na partição `/media/hd1/forgejo-cache/sccache`, deve eliminar travas residuais (`*.lock`) e temporários (`*.tmp*`) sem sobrecarregar o I/O com buscas recursivas lentas.
   - Deve validar a responsividade de cada subpasta hexadecimal (`0` a `f`) com timeout; caso uma subpasta esteja inacessível, deve expurgá-la e recriá-la, garantindo que o compilador não trave em blocos danificados.
4. **Reconciliação e Rerun Automático no Forgejo:**
   - Após a subida das stacks e validação da API local (`https://gambi.2lp.in/api/v1`), deve identificar execuções em estado `running` (6) ou `blocked` (7).
   - Deve cancelar o run órfão para liberar imediatamente o grupo de concorrência (`concurrency_group`) e solicitar o re-run (`/rerun`) automático.
5. **Preservação do HD Principal:**
   - Todos os dados, montagens e caches devem permanecer estritamente em `/media/hd1` (e secundários em `/media/hd2`), sem utilizar o SSD do sistema para armazenar caches de CI.

## 3. Critérios de Aceitação
- `scripts/hd-automount-recovery.sh` presente no repositório, com sintaxe válida (`bash -n`) e permissão de execução.
- Suíte de testes `tests/infra/test_hd_automount_recovery.sh` cobrindo:
  - Tratamento de parâmetros de entrada (`connect` e `disconnect`).
  - Funções de purga de containers, limpeza de processos FUSE e reparo NTFS.
  - Teste hermético da lógica de sanitização de cache com diretório temporário.
