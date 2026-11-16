# Especificação Técnica — Ticket #88: Adicionar Retentativas Resilientes no Download de Workflows no Teste de Auditoria

- **Ticket:** [#88](https://gambi.2lp.in/lumen/tulipa-infra/issues/88)
- **Branch:** `fix/88-adicionar-retentativas-com-backoff-no-download-de-workflows-em-teste-de-auditoria`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 8 (Quality Gate)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Durante a execução da suíte de testes de integração contínua no Forgejo Actions (Run #2163 / Task 2986), disparada pelo fechamento do ticket #87, o teste de auditoria de conformidade de workflows (`tests/infra/test_gost_workflows_audit.sh`) falhou abruptamente:

```text
-> Baixando workflows canônicos de gambi.2lp.in para diretório efêmero...
curl: (35) Recv failure: Connection reset by peer
FALHA: Não foi possível baixar build-images.yml de gost-ci.
curl: (35) OpenSSL SSL_connect: SSL_ERROR_SYSCALL in connection to gambi.2lp.in:443 
FALHA: Não foi possível baixar sync-mirrors.yml de gost-ci.
curl: (35) OpenSSL SSL_connect: SSL_ERROR_SYSCALL in connection to gambi.2lp.in:443 
FALHA: Não foi possível baixar ci.yml de gost.
```

### Causa Raiz
Simultaneamente ao push da branch principal, o proxy reverso Caddy no host de produção (`obizero`) foi reiniciado para emitir o novo certificado TLS e aplicar as rotas da stack do Gossnab Daemon (`gossnabd`).
Durante os segundos de encerramento (`SIGTERM`) e inicialização do Caddy, a porta 443 recusou conexões ou resetou o handshake TCP/TLS.
Como as invocações de `curl` no teste utilizavam apenas `-fsSL` sem nenhuma política de retentativa (`--retry`) ou backoff, a falha transitória de rede foi imediatamente tratada como erro fatal, derrubando a esteira com um falso-positivo.

---

## 2. Decisão Arquitetural e Justificativas Técnicas (para a Natasha)

Para eliminar essa fragilidade e garantir que o pipeline de CI seja resiliente a manutenções momentâneas no proxy de borda e oscilações de rede, consolidamos as seguintes diretrizes:

1. **Retentativa Abrangente em Nível de Transporte (`--retry 5 --retry-delay 2 --retry-all-errors`):**
   - O comportamento padrão de `--retry` do `curl` contempla exclusivamente códigos HTTP de erro transitório (408, 429, 500, 502, 503, 504), ignorando erros na camada TCP e TLS (como `Connection reset by peer`, `Connection refused` ou falha no handshake SSL).
   - A flag `--retry-all-errors` instrui o `curl` a retentar requisições mesmo diante de quedas de conexão ou falhas de transporte, cobrindo exatamente a janela de reinício do Caddy.
   - Definimos 5 tentativas com intervalo linear de 2 segundos entre elas (`--retry 5 --retry-delay 2`), associadas a timeouts explícitos de conexão (`--connect-timeout 10`) e tempo máximo total (`--max-time 30`).

2. **Isolamento em Função Helper Padronizada (`fetch_raw_workflow`):**
   - Centralizar as chamadas de download em uma função única reutilizável no script evita duplicação de argumentos e simplifica futuras alterações de infraestrutura de rede.
   - A função deve registrar tentativas e reportar claramente em caso de esgotamento das retentativas.

3. **Alternativas Descartadas:**
   - *Alternativa 1: Montar os arquivos dos outros repositórios via volume local no runner.*
     Descartada porque viola a hermeticidade da auditoria cruzada (Ticket #46), que exige obter a versão canônica publicada na forja remota, independente do layout de diretórios locais do host ou do workspace do runner.
   - *Alternativa 2: Apenas aumentar timeout de conexão (`--connect-timeout`).*
     Descartada porque um `Connection reset by peer` encerra o socket de forma síncrona e imediata pelo kernel do host; nenhum aumento estático de timeout impede a falha sem retentativa ativa.

---

## 3. Matriz de Rastreabilidade DD-TDD

| Requisito | Arquivo Afetado | Asserção / Teste de Validação |
| :--- | :--- | :--- |
| Função de download com retentativa resiliente | `tests/infra/test_gost_workflows_audit.sh` | Validação estática de parâmetros `--retry` e `--retry-all-errors` no script |
| Resiliência a reinício do proxy | `tests/infra/test_gost_workflows_audit.sh` | Suíte de testes executa com sucesso em ambiente real |
| Detecção de regressão (mutação) | `tests/infra/test_gost_workflows_audit.sh` | Mutante que remove `--retry` ou `--retry-all-errors` é capturado e reprovado |

---

## 4. Resultados do Quality Gate (Fase 8)
- `tests/infra/test_gost_workflows_audit.sh`: Aprovado (todos os critérios de retentativa e mutações validadas com sucesso).
- `bash -n tests/infra/test_gost_workflows_audit.sh`: Sintaxe bash validada com sucesso.
