# Especificação Técnica — Ticket #54: Purgar Redes e Volumes do Runner e Sanar Race Condition

> **Documentação elaborada para a Natasha.** 💖
> Este documento registra as decisões de arquitetura e resiliência da recuperação automática de discos (`hd-automount-recovery.sh`) após desconexões abruptas do HD2.

---

## 1. Contexto e Motivação

No nó `obizero`, o Forgejo Runner (baseado no Act) executa esteiras de compilação e testes CI em contêineres Docker isolados. Para cada job executado, o Act cria dinamicamente:
- Um contêiner de execução com prefixo `FORGEJO-ACTIONS-TASK-<job_id>`.
- Uma rede virtual bridge isolada com prefixo `WORKFLOW-<hash>`.
- Volumes temporários locais com formato `<hash 32 hexadecimais>-env` para injeção de variáveis de ambiente.

Em incidentes de oscilação elétrica ou desconexão transitória do disco `/media/hd2` (onde residem os repositórios Git e o cache de Actions), o script de automount (`scripts/hd-automount-recovery.sh`) é acionado pelo udev/systemd para remontar o volume, reparar o sistema de arquivos via `ntfsfix` e reestabilizar as esteiras interrompidas.

Entretanto, o processo anterior de recuperação sofria de três falhas críticas:
1. **Exaustão de sub-redes Docker (IPAM Pool Exhaustion):** `clean_runner_tasks()` eliminava apenas os contêineres (`FORGEJO-ACTIONS-TASK-*`), deixando dezenas de redes `WORKFLOW-*` e volumes temporários retidos no daemon. Ao reiniciar esteiras com matrizes de jobs simultâneos (ex.: GOST CI), o Docker falhava imediatamente na etapa `Set up job` com erro de criação de interface de rede.
2. **Condição de Corrida (*Race Condition*) entre Cancel e Rerun:** A rotina `recover_forgejo_jobs()` emitia `POST /cancel` e aplicava um `sleep 1` fixo antes do `POST /rerun`. Para esteiras pesadas, o cancelamento é processado de forma assíncrona no Forgejo; o comando de rerun enviado de forma precipitada colidia com o cancelamento em curso, abortando as tarefas recém-agendadas.
3. **Caminho Defasado do Banco SQLite:** A query de identificação de tarefas interrompidas consultava o caminho antigo `/mnt/hd/forgejo/data/forgejo.db`. Com a migração do SQLite para o SSD EXT4 (Ticket #73), o banco opera em `/var/lib/forgejo/db/forgejo.db`, tornando a query silenciosamente ineficaz.

---

## 2. Decisões Técnicas

```mermaid
flowchart TD
    A["Desconexão / Reconexão do HD2"] --> B["Acquire Preemption Lock"]
    B --> C["clean_mount_zombies + ntfsfix"]
    C --> D["clean_runner_tasks (Contêineres + Redes WORKFLOW-* + Volumes *-env)"]
    D --> E["Subida dos Serviços (Forgejo + Caches + Runner)"]
    E --> F["recover_forgejo_jobs"]
    F --> G["Consultar SQLite no SSD (/var/lib/forgejo/db/forgejo.db)"]
    G --> H["POST /cancel"]
    H --> I{"Polling Ativo de Cancelamento (Até 15s)?"}
    I -- "Cancelado" --> J["POST /rerun"]
    I -- "Timeout" --> J
```

### 2.1 Expurgo de Redes e Volumes Órfãos
Em `clean_runner_tasks()`:
- Purgar contêineres: `docker ps -q --filter "name=FORGEJO-ACTIONS-TASK-" | xargs -r docker rm -f`
- Purgar redes bridge: `docker network ls --format '{{.Name}}' | grep '^WORKFLOW-' | xargs -r docker network rm`
- Purgar volumes temporários: `docker volume ls --format '{{.Name}}' | grep -E '^[0-9a-f]{32}-env$' | xargs -r docker volume rm`

### 2.2 Sincronização Robusta (Polling sem Sleep Fixo)
Em `recover_forgejo_jobs()`:
- Substituir o `sleep 1` por um loop de espera ativa (polling a cada 1 segundo com teto defensivo de 15 segundos) verificando se a execução atingiu o estado cancelado/concluído (`status NOT IN (1, 6, 7)` ou via resposta da API do Forgejo) antes de emitir a requisição de `/rerun`.

### 2.3 Localização do Banco SQLite
- Alinhar a query ao caminho interno do contêiner Forgejo: `/var/lib/forgejo/db/forgejo.db` (SSD EXT4).
- Adicionar fallback para `/mnt/hd/forgejo/data/forgejo.db` para garantir retrocompatibilidade.

---

## 3. Critérios de Aceite

1. **Red Test:** `tests/infra/test_hd_automount_recovery.sh` atualizado com asserções estritas para:
   - Expurgo explícito de redes bridge `^WORKFLOW-`.
   - Expurgo explícito de volumes temporários `^[0-9a-f]{32}-env$`.
   - Remoção de `sleep 1` cego em favor de espera com polling ativo.
   - Consulta ao banco SQLite no SSD `/var/lib/forgejo/db/forgejo.db`.
2. **Green Implement:** Implementação em `scripts/hd-automount-recovery.sh` garantindo 100% de aprovação na suíte de testes.
3. **Mutation Test:** Testes de mutação herméticos comprovando a detecção de regressões caso a purga de redes/volumes ou a espera ativa sejam omitidas.
4. **Quality Gate:** Auditoria `bash -n` e execução dos testes de infraestrutura sem erros.
