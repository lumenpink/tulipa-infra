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
