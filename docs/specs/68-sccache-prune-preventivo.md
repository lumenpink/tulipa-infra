# Especificação Técnica — Ticket #68: Agente de Expurgo Preventivo do Sccache (`sccache-prune`)

## 1. Contexto & Objetivos
O `sccache` opera como cache de compilação distribuído/local desacoplado em [`/media/hd2/forgejo-cache/sccache`](file:///media/hd2/forgejo-cache/sccache). Embora possua um algoritmo LRU interno de controle de tamanho, sua execução ocorre de forma síncrona/reativa durante operações de gravação de novos artefatos quando o teto configurado (100 GiB) é alcançado, gerando overhead e latência de I/O em momentos críticos de build.

Esta especificação define o agente preventivo de limpeza `sccache-prune`, projetado para ser executado de forma assíncrona e independente, mantendo o diretório de cache permanentemente saneado e abaixo do limiar de purga síncrona.

---

## 2. Regras de Negócio e Comportamento Operacional

1. **Validação de Montagem do Disco:**
   - O agente só atua se o ponto de montagem do HD2 estiver ativo e responsivo (`mountpoint -q /media/hd2`).
2. **Purga por Tempo de Inatividade (Aging):**
   - Varredura nos subdiretórios de cache expurgando arquivos regulares que não foram acessados nem modificados nos últimos **30 dias** (`-atime +30 -mtime +30`).
   - Não remove diretórios ou a estrutura base (`0` a `f`, `preprocessor`).
3. **Controle de Teto Preventivo (*High Watermark*):**
   - Teto preventivo definido em **85 GB** (85% do teto configurado de 100 GiB).
   - Se o tamanho total do cache exceder 85 GB, o agente seleciona e remove os arquivos mais antigos (ordenados por data de acesso/modificação) até que a ocupação retorne para um patamar seguro de **70 GB**.
4. **Sanitização de Travas e Arquivos Órfãos:**
   - Remoção de arquivos de trava (`*.lock`) e temporários incompletos (`*.tmp*`) com mais de 120 minutos (2 horas) de idade, protegendo escritas ativas e limpando resíduos de eventuais interrupções anormais.
5. **Impacto Mínimo de Recursos:**
   - Prioridade de CPU `nice -n 19` e prioridade de I/O `ionice -c 3` (classe ociosa).
   - Execução diária via systemd timer (`sccache-prune.timer`) às 04:00 da manhã.
   - Envio de métricas e status para o journald via `logger -t sccache-prune`.

---

## 3. Critérios de Aceite & Verificação DD-TDD
- [ ] Script canônico em `scripts/sccache-prune.sh` com permissão de execução (`+x`) e sintaxe válida (`bash -n`).
- [ ] Units systemd em `roles/systemd/sccache-prune.service` e `roles/systemd/sccache-prune.timer`.
- [ ] Teste automatizado hermético em `tests/infra/test_sccache_prune.sh`:
  - Simulação de arquivos com mais de 30 dias sendo expurgados e arquivos recentes (< 2 dias) preservados.
  - Simulação do teto preventivo com purga em lote dos arquivos mais antigos até o patamar alvo.
  - Validação estática das units systemd e comandos `nice`/`ionice`.
- [ ] Testes de mutação cobrindo regressões na checagem de montagem, janelas de expurgo e filtros de exclusão.
