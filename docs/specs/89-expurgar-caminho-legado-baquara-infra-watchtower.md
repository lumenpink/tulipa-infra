# Especificação Técnica — Ticket #89: Expurgar Caminho Legado baquara-infra e Alinhar Auditoria do Watchtower

- **Ticket:** [#89](https://gambi.2lp.in/lumen/tulipa-infra/issues/89)
- **Branch:** `fix/89-expurgar-caminho-legado-baquara-infra-e-alinhar-gostver-em-teste-do-watchtower`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 8 (Quality Gate)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Durante a varredura da suíte completa de testes de infraestrutura, o script de auditoria `tests/audit_watchtower_decommission.sh` falhou ao ser executado:

```text
grep: /home/lumen/src/baquara-infra/GOSTVER: Arquivo ou diretório inexistente
  [FAIL] GOSTVER desatualizado.
❌ [RED TEST] Auditoria falhou.
```

### Causa Raiz
1. **Acoplamento a caminho absoluto legado:** O script definia de forma estática `REPO_DIR="/home/lumen/src/baquara-infra"`. Com a renúncia do nome antigo e renomeação canônica do repositório para `tulipa-infra` (Ticket #74), qualquer execução local ou em ambiente de CI isolado (`/workspace/...`) falha por inexistência do diretório.
2. **Escopo restrito de varredura:** O comando `find "$REPO_DIR/obizero/stacks" -name "*compose*.yml"` cobria apenas o nó `obizero` e a extensão `.yml`, ignorando manifestos `.yaml` (adotados em stacks como `gossnabd`, Ticket #87) e os demais nós da malha (`obione` e `obitwo`).

---

## 2. Decisão Arquitetural e Justificativas Técnicas (para a Natasha)

Para resguardar a integridade da auditoria e garantir total hermeticidade e portabilidade, estabelecemos as seguintes diretrizes:

1. **Desacoplamento de Diretório Raiz:**
   - Adotar a resolução dinâmica canônica baseada na localização física do próprio script:
     ```bash
     REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
     ```
   - Elimina qualquer pressuposição sobre o nome do diretório pai ou o caminho de montagem do container de CI.

2. **Varredura Abrangente de Manifestos Compose:**
   - Expandir a busca para cobrir todos os nós de infraestrutura e ambas as extensões suportadas pelo Docker Compose:
     ```bash
     find "$REPO_DIR"/obi*/stacks -type f \( -name "*compose*.yml" -o -name "*compose*.yaml" \)
     ```
   - Assegura que nenhum serviço Watchtower passe despercebido em nenhum dos nós (`obizero`, `obione`, `obitwo`).

3. **Verificação Consistente do GOSTVER:**
   - Validar que o arquivo `$REPO_DIR/GOSTVER` existe e contém declaração válida de `GOST_VERSION`, em conformidade com o padrão GOST.

4. **Alternativas Descartadas:**
   - *Alternativa 1: Criar symlink `/home/lumen/src/baquara-infra -> /home/lumen/src/tulipa-infra` no host.*
     Descartada terminantemente por criar dívida técnica externa, gambiarra de filesystem e falhar em ambientes de CI ou outros nós.

---

## 3. Matriz de Rastreabilidade DD-TDD

| Requisito | Arquivo Afetado | Asserção / Teste de Validação |
| :--- | :--- | :--- |
| Desacoplamento de `REPO_DIR` | `tests/audit_watchtower_decommission.sh` | Ausência da string `baquara-infra` no script |
| Varredura multissítio (`obi*/stacks`) | `tests/audit_watchtower_decommission.sh` | Validação de manifestos `.yml` e `.yaml` em todos os nós |
| Detecção de mutantes (Fase 7) | `tests/audit_watchtower_decommission.sh` | Mutante injetando label Watchtower e mutante de regressão de path detectáveis |

---

## 4. Resultados do Quality Gate (Fase 8)
- `tests/audit_watchtower_decommission.sh`: Aprovado (todos os critérios de auditoria e mutantes eliminados com sucesso).
- `bash -n tests/audit_watchtower_decommission.sh`: Sintaxe bash validada com sucesso.
