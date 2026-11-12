# Especificação Técnica — Ticket #85: Expansão do Timeout do HD Recovery para 15 Minutos

- **Ticket:** [#85](https://gambi.2lp.in/lumen/tulipa-infra/issues/85)
- **Branch:** `feat/85-expandir-timeout-do-hd-recovery-para-15-minutos`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 3 (Spec & Design)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Durante operações de recuperação de montagem de HD com `--pull missing`, contêineres cujas imagens tenham sido expurgadas do cache local (por exemplo, após `docker image prune -a`) necessitam efetuar download de imagens da rede externa (Docker Hub, LinuxServer, GitHub Packages).

Imagens como Jellyfin e Bazarr somam centenas de megabytes. Em redes residenciais sujeitas a flutuações de banda, latência alta ou rate-limit transitório, o timeout anterior de 300 segundos (5 minutos) mostrou-se insuficiente, arriscando o aborto abrupto do script pelo systemd (SIGTERM/SIGKILL) no meio do pull, deixando contêineres pela metade e gerando falha silenciosa de inicialização.

A parada temporária do ciclo de recuperação por até 15 minutos é plenamente aceitável e tolerável no contexto do homelab, ao passo que a não inicialização dos serviços de mídia gera interrupções severas de usabilidade.

---

## 2. Requisitos Técnicos e Arquitetura

### 2.1 Ajuste das Units Systemd
- **`roles/systemd/hd-recovery@.service`:**
  - Atualizar `TimeoutSec=900` (15 minutos).
- **`roles/systemd/hd-disconnect@.service`:**
  - Atualizar `TimeoutSec=900` (15 minutos) para garantir paridade operacional.
- **Sincronização no Host:**
  - Instalar em `/etc/systemd/system/` e executar `systemctl daemon-reload`.

### 2.2 Atualização da Suíte de Testes
- Atualizar [`tests/infra/test_media_manager_resilience.sh`](file:///home/lumen/src/tulipa-infra/tests/infra/test_media_manager_resilience.sh) para validar `TimeoutSec=900`.
- Manter e ajustar os testes de mutação associados.

---

## 3. Matriz de Rastreabilidade DD-TDD

| Requisito | Arquivo Afetado | Teste Automatizado |
| :--- | :--- | :--- |
| TimeoutSec=900 em hd-recovery@ | `roles/systemd/hd-recovery@.service` | `tests/infra/test_media_manager_resilience.sh` |
| TimeoutSec=900 em hd-disconnect@ | `roles/systemd/hd-disconnect@.service` | `tests/infra/test_media_manager_resilience.sh` |
