# Especificação Técnica — Ticket #81: Limitação de Recursos (CPU, I/O e Swap) do Forgejo Runner em obizero

- **Ticket:** [#81](https://gambi.2lp.in/lumen/tulipa-infra/issues/81)
- **Branch:** `perf/81-limitar-cpu-io-e-swap-do-forgejo-runner-em-obizero`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 3 (Especificação)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Durante a execução de pipelines pesadas de compilação na esteira de CI do Forgejo (como builds Rust com `cargo test` e `rust-lld` no contêiner `gost-ci-wasm`), o nó `obizero` enfrentou episódios críticos de saturação:
- *Load average* atingindo marcas superiores a 26.
- Porcentagem de *iowait* (`%iowait`) superando 70%.
- Alocação excessiva de swap no host (> 10 GB consumidos por processos efêmeros).

Esse fenômeno de *thrashing de swap* degrada agressivamente o subsistema de memória virtual e I/O do kernel Linux, gerando travamentos gerais no nó e interrupções bruscas em serviços de streaming de mídia em tempo real (Jellyfin).

### Causas Raiz
1. **Configuração de swap excessiva:** Em `container.options`, a diretiva `--memory-swap=12g` permitia que os contêineres de CI transbordassem até 5,5 GB de dados em swap de disco, competindo com a memória do sistema operacional.
2. **Prioridade indiferenciada de I/O de bloco:** O runner não especificava `--blkio-weight`, herdando o peso padrão de 500 do escalonador CFQ/BFQ, competindo em pé de igualdade com processos do host e discos de mídia.
3. **Paralelismo desordenado no compilador:** Sem a variável `CARGO_BUILD_JOBS`, o Cargo consultava a contagem total de processadores lógicos do host (8 núcleos) e disparava dezenas de tarefas concorrentes de `rustc`, gerando tempestades de troca de contexto contra a quota estrita de `--cpus=2.0`.

---

## 2. Decisão Arquitetural e Justificativas Técnicas (para a Natasha)

Para resguardar a integridade operacional e eliminar o *thrashing*, as seguintes escolhas foram consolidadas:

1. **Zero Swap para o Contêiner de CI (`--memory=6.5g --memory-swap=6.5g`):**
   - No Docker/cgroups, o valor de `--memory-swap` representa a soma total de RAM física alocada mais o espaço de Swap permitido (`RAM + Swap`).
   - Fixar `--memory-swap=6.5g` para uma alocação de `--memory=6.5g` define matematicamente que o contêiner tem cota zero de paginação em disco (`Swap = 0`).
   - Caso um processo de compilação exceda 6,5 GB de RAM real, o OOM killer atuará de forma pontual no contêiner efêmero de CI, abortando o job falho sem comprometer a estabilidade do nó ou o cache de disco do sistema.
   - *Alternativa descartada:* Ajustar apenas `--memory-swappiness=0` mantendo `--memory-swap=12g`. Essa abordagem foi descartada porque, sob pressão severa de páginas anônimas, o kernel ainda recorre ao swap configurado, reintroduzindo a degradação de I/O.

2. **Rebaixamento de Prioridade de I/O (`--blkio-weight=100`):**
   - O peso de I/O no cgroups varia entre 10 e 1000, com valor padrão 500.
   - Atribuir `--blkio-weight=100` concede ao contêiner de CI um peso cinco vezes menor do que os daemons nativos do host (Jellyfin, Caddy, Authelia, Sccache). Quando houver saturação de barramento SATA/USB, as leituras e gravações do host têm precedência garantida no escalonador.

3. **Restrição de Paralelismo do Cargo (`-e CARGO_BUILD_JOBS=2`):**
   - O contêiner já opera com cota de `--cpus=2.0`.
   - Ao injetar `CARGO_BUILD_JOBS=2`, restringe-se o grafo de compilação do Cargo a 2 instâncias simultâneas de `rustc`, eliminando contenção por vCPU, overhead de chaveamento de thread e acúmulo de ASTs pesadas na memória.

---

## 3. Matriz de Rastreabilidade DD-TDD

| Requisito | Arquivo Afetado | Teste Automatizado |
| :--- | :--- | :--- |
| Configuração Canônica do Runner | `obizero/stacks/forgejo-runner/config.yaml.example` | `tests/infra/test_forgejo_runner_resource_limits.sh` |
| Instância Ativa em Produção | `/home/lumen/stacks/forgejo-runner/config.yaml` | `tests/infra/test_forgejo_runner_resource_limits.sh` |
| Restrição de Swap (`--memory-swap=6.5g`) | `config.yaml` / `config.yaml.example` | `test_forgejo_runner_resource_limits.sh` |
| Prioridade de I/O (`--blkio-weight=100`) | `config.yaml` / `config.yaml.example` | `test_forgejo_runner_resource_limits.sh` |
| Concorrência do Cargo (`CARGO_BUILD_JOBS=2`) | `config.yaml` / `config.yaml.example` | `test_forgejo_runner_resource_limits.sh` |
