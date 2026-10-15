# Especificação Técnica: Correção de Healthcheck do Container indieinabox_cron no Obitwo

- **Ticket**: [#12](https://github.com/lumenpink/baquara/issues/12)
- **Status**: Proposto / Em Especificação
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação
Na stack do blog no nó `obitwo` (`obitwo/stacks/blog/compose.yml`), o serviço `cron` reutiliza a imagem `lumenpink/indieinabox:latest` executando o comando `cron` (`command: [ "cron" ]`).

A imagem base define em seu Dockerfile uma instrução de verificação de integridade voltada ao servidor web Caddy:
```dockerfile
HEALTHCHECK CMD curl -f http://localhost:2019/metrics || exit 1
```

Como o container `indieinabox_cron` atua estritamente como executor de tarefas agendadas em segundo plano (PHP/CLI) e não possui o webserver Caddy ativo na porta 2019, todas as tentativas de healthcheck falham com `curl: (7) Failed to connect to localhost:2019`, colocando o container em estado perpétuo de `unhealthy`.

---

## 2. Contrato Técnico e Critérios de Correção

### 2.1 Sobrescrita de Healthcheck no Docker Compose (`obitwo/stacks/blog/compose.yml`)
- O serviço `cron` deve declarar explicitamente uma seção `healthcheck` apropriada para workers de cron, sobrescrevendo a instrução herdada da imagem:
  ```yaml
    healthcheck:
      test: [ "CMD-SHELL", "pgrep -f cron > /dev/null || exit 1" ]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 10s
  ```

### 2.2 Invariantes de Operação
- O serviço `web` (`indieinabox_web`) deve manter a sua configuração e verificação padrão de porta web.
- O container `indieinabox_cron` em produção no host `obitwo` deve transicionar para o estado `healthy` após atualização do compose.

---

## 3. Critérios de Verificação Automatizada (Testes)
- [ ] Teste estático valida presença da diretiva `healthcheck:` no serviço `cron` em `obitwo/stacks/blog/compose.yml`.
- [ ] Teste estático valida que o teste utiliza `pgrep -f cron` em vez do endpoint Caddy `localhost:2019`.
- [ ] Teste estático valida a sintaxe YAML do compose com `docker compose config`.
