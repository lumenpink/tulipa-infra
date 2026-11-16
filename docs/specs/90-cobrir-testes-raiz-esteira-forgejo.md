# Especificação Técnica — Ticket #90: Cobertura de Testes da Raiz de tests na Esteira do Forgejo

- **Ticket:** [#90](https://gambi.2lp.in/lumen/tulipa-infra/issues/90)
- **Branch:** `fix/90-cobrir-testes-da-raiz-de-tests-na-execucao-da-esteira-do-forgejo`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 8 (Quality Gate)
- **Responsável:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O workflow de integração contínua do repositório em `.forgejo/workflows/ci.yml` utilizava a seguinte construção para executar os scripts da suíte:

```yaml
      - name: "Run Shell Test Suites"
        run: |
          for t in tests/**/*.sh; do
            echo "Running $t..."
            bash "$t"
          done
```

### Causa Raiz
No Bash padrão (versões 4.0+), o operador recursivo `**` só é interpretado como busca em profundidade arbitrária quando a opção de shell `globstar` está ativada (`shopt -s globstar`).
Quando `globstar` está desativado (comportamento padrão do shell no runner):
- `tests/**/*.sh` é interpretado estritamente como `tests/*/*.sh` (exatamente dois níveis de diretório).
- Qualquer script de teste localizado diretamente sob `tests/*.sh` (como `tests/audit_watchtower_decommission.sh`) é solenemente ignorado pela esteira, criando um ponto cego crítico onde testes quebrados podem passar despercebidos pelo pipeline.

---

## 2. Decisão Arquitetural e Justificativas Técnicas (para a Natasha)

Para resguardar a integridade da esteira e garantir que absolutamente nenhum teste da árvore fique de fora da verificação contínua, estabelecemos as seguintes diretrizes:

1. **Ativação Explícita de `globstar` e `nullglob`:**
   - Injetar no step de execução:
     ```bash
     shopt -s globstar nullglob
     ```
   - `globstar` permite a expansão do padrão `tests/**/*.sh` tanto para a raiz `tests/*.sh` quanto para qualquer profundidade de subpastas (`tests/infra/*.sh`, `tests/mail/*.sh`, etc.).
   - `nullglob` garante que se nenhuma correspondência for encontrada, o padrão expande para uma lista vazia em vez de iterar sobre a string literal `tests/**/*.sh`.

2. **Teste de Auditoria da Esteira (`tests/infra/test_forgejo_ci_workflow.sh`):**
   - Criação de um teste hermético que audita estaticamente o manifesto `.forgejo/workflows/ci.yml`.
   - O teste valida a presença de `shopt -s globstar` e compara a lista de arquivos capturados pelo glob com a lista real de scripts `.sh` encontrados via `find tests/`, exigindo paridade de 100%.

3. **Alternativas Descartadas:**
   - *Alternativa 1: Mover todos os scripts de `tests/*.sh` para subdiretórios específicos.*
     Embora organizada, essa restrição dependeria de disciplina manual futura e não impediria que a Natasha ou qualquer colaboradora adicionasse um teste na raiz sem que a CI o rodasse.
   - *Alternativa 2: Trocar por `find tests/ -name "*.sh" -exec bash {} +`.*
     Embora funcional, o loop idiomático bash com `globstar` preserva controle fino de logging (`echo "Running $t..."`) e interrupção controlada em caso de falha (`set -e`).

---

## 3. Matriz de Rastreabilidade DD-TDD

| Requisito | Arquivo Afetado | Asserção / Teste de Validação |
| :--- | :--- | :--- |
| Configuração de globstar no workflow | `.forgejo/workflows/ci.yml` | Presença de `shopt -s globstar` em `ci.yml` |
| Cobertura integral de testes | `.forgejo/workflows/ci.yml` | `test_forgejo_ci_workflow.sh` valida paridade total entre glob e find |
| Detecção de mutação (Fase 7) | `tests/infra/test_forgejo_ci_workflow.sh` | Mutante sem globstar detecta ausência de testes da raiz |

---

## 4. Resultados do Quality Gate (Fase 8)
- `tests/infra/test_forgejo_ci_workflow.sh`: Aprovado (todos os critérios de auditoria do workflow e mutantes eliminados com sucesso).
- `bash -n tests/infra/test_forgejo_ci_workflow.sh`: Sintaxe bash validada com sucesso.
