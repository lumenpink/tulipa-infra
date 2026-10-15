# Especificação Técnica: Remoção do Serviço Obsoleto WeTTY (web-terminal) no Obizero

- **Ticket**: [#8](https://github.com/lumenpink/baquara/issues/8)
- **Status**: Proposto / Em Especificação
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
Na stack `obizero/stacks/filebrowser/compose.yml`, além do serviço `filebrowser`, existia o serviço auxiliar `terminal` baseado na imagem `wettyoss/wetty:latest`.

O container vinha sofrendo de *CrashLoopBackOff* persistente devido à ausência das variáveis de segurança exigidas pelas versões modernas do WeTTY (`--allowed-origin` / `ALLOWEDORIGINS`). Como o acesso administrativo ao nó `obizero` é realizado diretamente via SSH sobre a rede Tailscale e o terminal web não é utilizado na operação regular, decidiu-se por sua depreciação e remoção completa da infraestrutura.

---

## 2. Contrato Técnico e Critérios de Limpeza

### 2.1 Alteração no Docker Compose (`obizero/stacks/filebrowser/compose.yml`)
- O arquivo deve conter exclusivamente o serviço `filebrowser`.
- O bloco `terminal:` com imagem `wettyoss/wetty:latest`, mapeamento de porta `3002:3000` e variáveis associadas (`SSHHOST`, `SSHPORT`, `SSHUSER`, `extra_hosts`) deve ser integralmente suprimido.
- A porta `3002` do host deve ser liberada.

### 2.2 Preservação do Serviço FileBrowser
- O serviço `filebrowser` deve permanecer inalterado:
  - Imagem: `filebrowser/filebrowser:latest`
  - Porta: `8082:80`
  - Volumes: `/home/lumen:/srv` e `./data/filebrowser.db:/database/filebrowser.db`

### 2.3 Saneamento Operacional no Host Local
- O container Docker `web-terminal` em execução no Docker daemon local deve ser interrompido e removido:
  ```bash
  docker rm -f web-terminal
  ```
- O arquivo `/home/lumen/stacks/filebrowser/compose.yml` deve ser sincronizado com a nova versão sem o serviço `terminal`.

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] Teste estático valida que `obizero/stacks/filebrowser/compose.yml` NÃO contém o serviço `terminal`.
- [ ] Teste estático valida que `obizero/stacks/filebrowser/compose.yml` NÃO expõe a porta `3002`.
- [ ] Teste estático valida que `obizero/stacks/filebrowser/compose.yml` mantém a integridade do serviço `filebrowser`.
