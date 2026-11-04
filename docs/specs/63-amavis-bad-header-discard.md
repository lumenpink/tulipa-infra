# Especificação Técnica — Descarte de Bad Headers no Amavis (#63)

- **ID do Ticket:** #63
- **Status:** Em Progresso (Fase 3: Spec)
- **Autora:** Lumen
- **Alinhamento:** GOST 1.5.0

## 1. Contexto & Motivação
Quando o servidor de correio (`mailserver` Docker Mailserver) recebe mensagens externas com cabeçalhos malformados (`BAD-HEADER-0`), a configuração padrão do Amavis emite um DSN de bounce com remetente vazio (`<>`). Como a rota de saída está configurada via relay para o SMTP2GO e o SMTP2GO rejeita remetentes em branco por padrão (`550 to send email from a blank sender, enable blank senders`), ocorrem bounces recorrentes que degradam a métrica de entrega.

## 2. Requisitos Técnicos
1. Incluir arquivo [`obizero/stacks/mail/static/dms/config/amavis.cf`](file:///home/lumen/src/baquara-infra/obizero/stacks/mail/static/dms/config/amavis.cf) definindo `$final_bad_header_destiny = D_DISCARD;`.
2. Validar que o script de setup do Docker Mailserver monta e injeta `/tmp/docker-mailserver/amavis.cf` em `/etc/amavis/conf.d/50-user`.
3. Criar teste automatizado em `tests/mail/test_amavis_bad_header_discard.sh` comprovando a presença e a diretiva `D_DISCARD`.

## 3. Critérios de Aceitação
- Teste `test_amavis_bad_header_discard.sh` aprovado.
- `cccp check --strict` aprovado com 100% de conformidade.

## 4. Checklist GOST DD-TDD
- [x] **Fase 1: Ticket** — Ticket #63 aberto no Forgejo e mapeado.
- [x] **Fase 2: Branch** — Branch `fix/63-replicar-descarte-de-bad-headers-no-amavis-em-baquara-infra` criada.
- [x] **Fase 3: Spec** — Documento técnico redigido.
- [x] **Fase 4: Red Test** — Criado `test_amavis_bad_header_discard.sh` falho.
- [x] **Fase 5: Green Implement** — Adicionado `amavis.cf` com `D_DISCARD`.
- [x] **Fase 6: Refactor** — Limpeza e validação de scripts.
- [x] **Fase 7: Mutation Test** — Mutante com `D_BOUNCE` neutralizado.
- [x] **Fase 8: Quality Gate** — Teste automatizado 100% aprovado.
- [x] **Fase 9: Finish & Close** — Changelog atualizado e fechamento canônico.
