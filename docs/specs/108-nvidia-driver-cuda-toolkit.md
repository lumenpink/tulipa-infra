# Especificação Técnica — Ticket #108: `nvidia-driver` e `nvidia-cuda-toolkit` (`nvcc`) em `obizero`

## 1. Contexto e Objetivos
Para crash recovery completo em `obizero`, o instalador `obizero/install_obizero.sh` já habilita `non-free` e `non-free-firmware`, mas delegava apenas o `nvidia-container-toolkit` para `shared/install_docker.sh` sem instalar o `nvidia-driver` nem o compilador/toolkit CUDA (`nvcc`).

## 2. Decisão (Para a Natasha)
- **Pacotes oficiais Debian Trixie (`nvidia-driver` + `nvidia-cuda-toolkit`):**
  - Evita repositórios externos da NVIDIA no host; `nvidia-cuda-toolkit` (`12.4.131~12.4.1-2`) alinha diretamente com `nvidia-driver` (`550.163.01-2`, CUDA `12.4`).
  - Executado no bloco `CORE` de `obizero/install_obizero.sh` antes de `shared/install_docker.sh` quando GPU NVIDIA é detectada (`lspci` ou `nvidia-smi`).

## 3. Critérios de Aceite DD-TDD
- [x] `tests/infra/test_install_obizero_completeness.sh` valida a instalação de `nvidia-driver` e `nvidia-cuda-toolkit` em `obizero/install_obizero.sh`.
