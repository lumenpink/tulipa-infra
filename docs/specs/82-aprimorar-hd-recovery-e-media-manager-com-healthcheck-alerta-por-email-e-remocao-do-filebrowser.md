# Especificação Técnica — Ticket #82: Aprimoramento do HD Recovery e Media Manager com Healthcheck, Alerta por E-mail e Remoção do Filebrowser

- **Ticket:** [#82](https://gambi.2lp.in/lumen/tulipa-infra/issues/82)
- **Branch:** `feat/82-aprimorar-hd-recovery-e-media-manager-com-healthcheck-alerta-por-email-e-remocao-do-filebrowser`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 3 (Spec & Design)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Durante operações de manutenção física, quedas de energia e limpeza do daemon Docker (`docker image prune -a`), observou-se que:
1. O uso estrito de `--pull never` impedia que contêineres subissem caso as imagens tivessem sido expurgadas do cache local, deixando serviços cruciais como os *Arr* e *Jellyfin* desinstanciados. O receio anterior era estourar o limite de 180s do systemd durante pulls longos.
2. Não havia telemetria passiva: quando um HD desconectava ou sofria interrupção, o administrador não recebia notificações sobre o estado da recuperação.
3. A stack legada do Filebrowser foi descontinuada, mas os scripts de recuperação e monitoramento continuavam tentando parar, iniciar e auditar essa stack inexistente.
4. O `media-manager` realizava checagem ingênua via `docker ps`: contêineres ausentes eram tratados apenas como avisos suaves (*warnings*), e contêineres em loop ou travados internamente apareciam como "operacionais" porque o Docker reportava `Up` sem checagem de saúde na camada de aplicação.

Para sanar essas fragilidades e garantir total previsibilidade para a manutenção pela Natasha:
- Implementa-se uma política de pull resiliente com `--pull missing` e expansão do timeout do systemd para 300s.
- Envia-se um relatório por e-mail para `hi@lumen.pink` ao final da recuperação, discriminando explicitamente quais serviços estão **ON** e quais estão **OFF**.
- Remove-se qualquer referência residual à stack do Filebrowser.
- Substitui-se a listagem cega por *Health Probes* HTTP/TCP ativos em nível de aplicação.

---

## 2. Requisitos Técnicos e Arquitetura

### 2.1 Política de Pull e Ajuste do Timeout do Systemd
- **Units Systemd (`hd-recovery@.service` e `hd-disconnect@.service`):**
  - Elevar `TimeoutSec` de `180` para `300` segundos.
- **Scripts (`hd-automount-recovery.sh` e `media-manager`):**
  - Substituir `--pull never` por `--pull missing`.
  - Garantir que contêineres cujas imagens já existam no cache subam instantaneamente sem tocar na rede.
  - Para imagens ausentes, o Docker efetuará o pull se houver conectividade. Caso não haja WAN, o comando falha rapidamente sem corromper o processo de montagem.

### 2.2 Telemetria e Alerta por E-mail ao Fim do Recover
- **Destinatário Canônico:** `hi@lumen.pink`.
- **Utilitário de Transporte:** `/usr/bin/msmtp` (perfil padrão do host).
- **Momento do Disparo:** Ao final da rotina de recuperação (`connect` no `hd-automount-recovery.sh` ou `recover` no `media-manager`).
- **Formato do E-mail:**
  - Assunto: `[Tulipa Homelab] Recuperação de HD <UUID> - Status: <SUCESSO|FALHA>`
  - Corpo:
    - Data/hora e evento (conexão/reconexão).
    - Status de montagem do HD afetado (`/media/hd1` ou `/media/hd2`).
    - Lista discriminada de cada serviço: `[ON] <serviço>` ou `[OFF] <serviço> (<motivo>)`.
    - Resumo final: "Todos os serviços estão operacionais" ou "X serviço(s) requerem intervenção manual".
- **Defesa Não-Bloqueante:** O envio de e-mail deve executar com timeout estrito (`timeout 10 msmtp ... || true`) para que falhas de DNS ou SMTP nunca impeçam a finalização da rotina de recuperação.

### 2.3 Decomissionamento do Filebrowser
- Remover a variável `FILEBROWSER_COMPOSE` e suas invocações (`docker compose up/stop`) em `scripts/hd-automount-recovery.sh` e `scripts/media-manager`.
- Remover a entrada de Filebrowser do array de stacks auditadas no `media-manager`.
- Atualizar a suíte de testes de resiliência e integridade.

### 2.4 Health Probes Ativos em Nível de Aplicação
- Implementar checagem ativa HTTP/TCP para cada serviço da stack de mídia:
  - **jellyfin:** `http://127.0.0.1:8096/health` (HTTP 200)
  - **sonarr:** `http://127.0.0.1:8989/ping` (HTTP 200)
  - **radarr:** `http://127.0.0.1:7878/ping` (HTTP 200)
  - **prowlarr:** `http://127.0.0.1:9696/ping` (HTTP 200)
  - **readarr:** `http://127.0.0.1:8788/ping` (HTTP 200)
  - **bazarr:** `http://127.0.0.1:6767/` ou `/api` (HTTP 200)
  - **jellyseerr:** `http://127.0.0.1:5055/api/v1/status` (HTTP 200)
  - **audiobookshelf:** `http://127.0.0.1:13378/healthcheck` (HTTP 200)
  - **qbittorrent:** `http://127.0.0.1:8181/` (HTTP 200)
  - **komga:** `http://127.0.0.1:25600/` (HTTP 200/302)
  - **suwayomi:** `http://127.0.0.1:4567/` (HTTP 200)
  - **unmanic:** `http://127.0.0.1:8888/` (HTTP 200)
- Critério de falha: Se o contêiner não existir, não estiver ativo ou a requisição falhar (timeout de 2 segundos ou código HTTP diferente do esperado), o serviço deve ser listado como `[OFF] / [ERRO]` e a anomalia deve ser contabilizada no resumo final com código de saída não-zero quando em modo estrito.

---

## 3. Matriz de Rastreabilidade DD-TDD

| Requisito | Arquivo Afetado | Teste Automatizado |
| :--- | :--- | :--- |
| Pull Missing & Timeout 300s | `scripts/hd-automount-recovery.sh`, `scripts/media-manager`, `roles/systemd/hd-recovery@.service` | `tests/infra/test_hd_recovery_resilience.sh` |
| Alerta por E-mail | `scripts/hd-automount-recovery.sh`, `scripts/media-manager` | `tests/infra/test_hd_recovery_resilience.sh` |
| Remoção do Filebrowser | `scripts/hd-automount-recovery.sh`, `scripts/media-manager` | `tests/infra/test_media_manager_resilience.sh` |
| Healthcheck HTTP/TCP | `scripts/media-manager` | `tests/infra/test_media_manager_resilience.sh` |
