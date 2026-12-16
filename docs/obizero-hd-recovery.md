# Contrato de Automount e Recovery de Discos USB no `obizero`

Documento permanente consolidado a partir do ticket #51.

## 1. Contexto

Serviços do `obizero` (Forgejo, Forgejo Runner, caches e stack de mídia) operam com persistência alocada nos discos externos `/media/hd1` (UUID `9830CEF930CEDCFE`) e `/media/hd2`, mantendo a partição raiz `/` protegida contra exaustão de espaço. Em caso de instabilidade física do barramento USB ou falha transitória de leitura, o sistema de arquivos NTFS pode acumular inconsistências no journal/MFT, instâncias de `mount.ntfs-3g` podem travar em estado `D`, e tarefas do `forgejo-runner` tornam-se zumbis.

A rotina canônica `scripts/hd-automount-recovery.sh` garante parada limpa, reparo preventivo e reconciliação automática.

## 2. Requisitos Técnicos

1. **Purga e Desconexão Limpa (`disconnect`):**
   - Pausa as stacks dependentes via Docker Compose e força a eliminação de containers de tarefas do runner (`FORGEJO-ACTIONS-TASK-*`).
   - Encerra instâncias residuais do `mount.ntfs-3g` e efetua `fusermount -u -z` ou `umount -f -l` no ponto de montagem afetado.
2. **Reparo Preventivo de Sistema de Arquivos (`ntfsfix`):**
   - Resolve o nó de bloco correspondente ao UUID (`/dev/disk/by-uuid/<UUID>`).
   - Executa `/usr/bin/ntfsfix -b -d <DEV_NODE>` para resetar o *dirty flag*, limpar o journal e remover flags espúrias de bad clusters antes da montagem.
3. **Reconciliação e Rerun Automático no Forgejo (`connect`):**
   - Após subida das stacks e validação da API (`https://gambi.2lp.in/api/v1`), identifica execuções em estado `running` (6) ou `blocked` (7).
   - Cancela o run órfão para liberar o `concurrency_group` e solicita `/rerun` automático.
4. **Desacoplamento de `sccache`:**
   - Conforme decisão posterior (#83), `scripts/hd-automount-recovery.sh` não referencia nem interrompe o daemon `sccache` (que opera em `/var/cache/sccache` no SSD).

## 3. Verificação

- `scripts/hd-automount-recovery.sh` com sintaxe válida (`bash -n`) e permissão de execução.
- Cobertura automatizada em `tests/infra/test_hd_automount_recovery.sh`.
