# Spec #145: Deploy do Trama em modo condomínio no `obitwo` (`trama.2lp.in` + `blau.2lp.in`)

- **Ticket:** #145
- **Branch:** `feat/145-ops-trama-deploy-em-modo-condominio-adotar-tenant-trama-2lp-in-criar-tenant-blau-2lp-in-e-gerar-tokens`

## Contexto e Objetivo
Migrar a stack existente do Trama no `obitwo` (`obitwo/stacks/trama/`) do modo de domínio único (`TRAMA_DB`/`TRAMA_SECRETS_DIR`) para o modo condomínio multi-tenant por domínio (`TRAMA_TENANTS_DIR=/data/tenants`, ADR-007 de `lumen/trama`), adotando a instância viva de `trama.2lp.in` sem perda de dados e criando o tenant `blau.2lp.in` sem adicionar serviço, porta ou contêiner novo.

## Decisões e Alternativas Descartadas
1. **Substituição de `TRAMA_DB`/`TRAMA_SECRETS_DIR` por `TRAMA_TENANTS_DIR=/data/tenants`:**
   - **Escolhido:** Remover `TRAMA_DB`, `TRAMA_SECRETS_DIR`, `TRAMA_MEDIA_DIR`, `TRAMA_HANDLE`, `TRAMA_BASE_URL`, `TRAMA_DISPLAY_NAME` e `TRAMA_PASSWORD` do `.env.example` (e do `.env` em produção), mantendo apenas `APP_UID`, `APP_GID`, `TRAMA_VERSION`, `TRAMA_BIND` e `TRAMA_TENANTS_DIR=/data/tenants`.
   - **Descartado:** Manter `TRAMA_DB` ou `TRAMA_SECRETS_DIR` junto de `TRAMA_TENANTS_DIR` (o servidor Trama recusa subir por configuração ambígua) ou deixar `TRAMA_PASSWORD` no `.env` do servidor.
2. **Adoção direta por movimentação de arquivos (`trama.2lp.in`):**
   - **Escolhido:** Com o contêiner parado, mover `trama.db`, `media/` e `secrets/` (preservando `0700` e UID/GID `1001:1001`) para `/data/tenants/trama.2lp.in/` e criar `tenant.toml` com `handle = "lumen"` e `domain = "trama.2lp.in"`.
   - **Descartado:** Exportação/reimportação de banco ou recriação do zero (perderia posts, reações, chaves e tokens existentes).
3. **Política de segredo zero:**
   - **Escolhido:** A senha inicial da Blau (`TRAMA_PASSWORD` passado apenas em memória para `trama-identity tenant-create blau.2lp.in`) e os tokens Micropub (`post:write`, `media:upload`, `reactions:read`) não são persistidos em arquivos de credenciais, logs, commits ou comentários de ticket; são exibidos exclusivamente na sessão interativa com a operadora.
   - **Descartado:** Salvar tokens em `.credentials` no host ou registrá-los no fechamento do ticket (repositório público).

## Critérios de Aceitação
- `obitwo/stacks/trama/.env.example` documenta `TRAMA_TENANTS_DIR=/data/tenants` e não contém `TRAMA_DB`, `TRAMA_SECRETS_DIR` nem `TRAMA_PASSWORD`.
- `tests/infra/test_obitwo_trama_stack.sh` (incluindo mutantes) e `docker compose config -q` passam.
- No `obitwo`, `https://trama.2lp.in/healthz`, `https://blau.2lp.in/healthz` e `/.well-known/oauth-authorization-server` em ambos os domínios respondem `200` com issuers próprios; `trama.2lp.in` preserva os posts existentes da Lumen e `blau.2lp.in` serve o h-card da Blau.
