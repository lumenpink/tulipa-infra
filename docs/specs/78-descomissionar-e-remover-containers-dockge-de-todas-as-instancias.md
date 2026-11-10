# Especificação Técnica — Ticket #78: Descomissionamento e Expurgo do Dockge em Todas as Instâncias

- **Ticket:** [#78](https://gambi.2lp.in/lumen/baquara-infra/issues/78)
- **Branch:** `fix/78-descomissionar-e-remover-containers-dockge-de-todas-as-instancias`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 9 (Concluído)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O gerenciamento da infraestrutura do homelab e dos nós em nuvem é 100% conduzido de forma declarativa e versionada como código via repositório git e utilitários CLI canônicos (`cccp`, `docker compose`).

A interface gráfica web provida pelo **Dockge** (`louislam/dockge`):
1. **Consome recursos desnecessários:** Cada container consome memória e ciclos de CPU em instâncias com recursos estritos (VPS OCI com apenas 1 GB de RAM).
2. **Amplia a superfície de ataque:** Acesso e mapeamento do socket Docker (`/var/run/docker.sock`) exposto a um painel web autenticado.
3. **Inconsistência arquitetural:** O Dockge já havia sido removido do `obione` (Ticket #9), mas ainda permanecia declarado no `obitwo/stacks/infra/compose.yml`, no script compartilhado `shared/run_base_containers.sh`, nos instaladores, no split-horizon DNS (`dockge.lumen.pink`) e nos cards da Homepage no `obizero`.

Esta especificação define o expurgo total e definitivo do Dockge em todos os três hosts (`obizero`, `obione`, `obitwo`).

---

## 2. Requisitos Arquiteturais e Contratos

### 2.1 Descomissionamento no `obitwo`
- **`obitwo/stacks/infra/compose.yml`:**
  - Remover integralmente o bloco do serviço `dockge:`.
  - O compose file deve conter unicamente o serviço `caddy_edge` conectado na rede externa `public_net`.
- **`obitwo/stacks/infra/static/caddy/Caddyfile`:**
  - Remover o bloco de proxy reverso `dockge.{$DOMAIN:lohn.in} { ... reverse_proxy dockge:5001 }`.

### 2.2 Saneamento dos Scripts Base e Instaladores
- **`shared/run_base_containers.sh`:**
  - Remover a rotina `docker run` que subia o container Dockge. O script deve apenas assegurar a criação da rede `public_net` ou ser higienizado.
- **`obizero/install_obizero.sh`, `obione/install_obione.sh`, `obitwo/install_obitwo.sh`:**
  - Remover ou neutralizar invocações legadas a containers dockge.

### 2.3 Saneamento de DNS Split-Horizon (`obione/stacks/dns/static/dnsmasq.conf`)
- Remover a entrada host-record residual:
  `host-record=dockge.lumen.pink,100.90.43.39,fd7a:115c:a1e0::aa34:2b28`.

### 2.4 Saneamento do Dashboard Homepage (`obizero/stacks/infra/static/homepage/services.yaml`)
- Remover os cards de serviço:
  - `Dockge`
  - `Dockge obione`
  - `Dockge obitwo`

### 2.5 Limpeza de Dados Residuais
- Purgar diretório de dados em disco `data/dockge/`.

---

## 3. Critérios de Aceite e Verificação DD-TDD

- [x] Fase 4 (Red Test): O teste automatizado `tests/infra/test_dockge_decommission_all.sh` falha ao detectar serviços, rotas, scripts ou entradas DNS do Dockge.
- [x] Fase 5 (Green Implement): Com o expurgo completo dos arquivos e blocos declarativos, a suíte de testes passa com 100% GREEN.
- [x] Fase 6 (Refactor): Nenhum resquício de `louislam/dockge` ou portas `5001` permanece nos manifestos do repositório.
- [x] Fase 7 (Mutation): Mutante introduzindo declaração artificial de `dockge:` é imediatamente capturado e reprovado pelo teste.
- [x] Fase 8 (Quality Gate): Verificação estrita de sintaxe via `bash -n` e integridade das composições compose e Caddyfiles.
