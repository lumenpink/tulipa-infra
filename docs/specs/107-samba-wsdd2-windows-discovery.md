# Especificação Técnica — Ticket #107: Descoberta Samba no Windows via `wsdd2`

## 1. Contexto e Objetivos
Clientes Windows 10/11 desabilitaram a descoberta legada via SMBv1/NetBIOS e dependem de **WS-Discovery** para listar compartilhamentos Samba na aba "Rede" do Explorer.

## 2. Decisão (Para a Natasha)
- **Pacote `wsdd2` (em vez de `wsdd`):** disponível nativamente no repositório `debian trixie/main` (`1.8.7+dfsg-1.2`), leve e com unit `systemd` integrada (`wsdd2.service`).

## 3. Critérios de Aceite DD-TDD
- [x] `tests/infra/test_samba_tojpg.sh` valida a inclusão e ativação de `wsdd2` em `obizero/install_obizero.sh`.
