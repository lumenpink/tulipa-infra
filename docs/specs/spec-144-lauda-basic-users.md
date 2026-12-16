# Spec #144: Configuração de `LAUDA_BASIC_USERS` e atualização do `lauda-server` no `obizero`

- **Ticket:** #144 (coordenado com `lumen/lauda#204` e `lumen/lauda#213`, PR `#214` / `96ce3a4`)
- **Branch:** `feat/144-ops-lauda-atualizar-o-conteiner-do-lauda-server-e-configurar-lauda-basic-users-invalidar-credencial-basic-vazada`

## Contexto e Objetivo
O `lumen/lauda` removeu o mapa literal de credenciais Basic no commit `96ce3a4`, passando a exigir `LAUDA_BASIC_USERS` (`usuario:senha` separados por `;`) em modo fail-closed (sem a variável, login HTTP e Basic DAV recusam todos os usuários por senha; JWT e tokens de serviço permanecem inalterados). O contêiner em produção no `obizero` ainda executava uma imagem anterior a esse build.

## Decisões e Alternativas Descartadas
1. **Declaração da variável em `obizero/stacks/mail/compose.yaml` (`LAUDA_BASIC_USERS=${LAUDA_BASIC_USERS}`):**
   - **Escolhido:** Passar `LAUDA_BASIC_USERS=${LAUDA_BASIC_USERS}` sem valor padrão (`:-`) no `compose.yaml` e documentar `LAUDA_BASIC_USERS=` vazio em `obizero/stacks/mail/.env.example`, mantendo consistência com `LAUDA_SMTP_USERNAME`, `LAUDA_SMTP_PASSWORD` e `LAUDA_JWT_SECRET` e com a regra `test_no_hardcoded_compose_secrets.sh`.
   - **Descartado:** Colocar fallback hardcoded no `compose.yaml` ou exemplo literal de senha no `.env.example` (reintroduziria risco de credencial pública).
2. **Referência da imagem do `lauda-server`:**
   - **Escolhido:** Manter `gambi.2lp.in/lumen/lauda-server:latest`, que é a referência publicada pelo job `deploy-server` do `lumen/lauda`, executando `docker compose pull lauda-server` + `up -d lauda-server` no `obizero` e registrando o digest exato em execução no fechamento do ticket.
   - **Descartado:** Travar um `@sha256:...` fixo no `compose.yaml`, pois o CD atual do `lumen/lauda` executa `docker compose up -d --no-build lauda-server` sobre `:latest` e ficaria impedido de atualizar em deploys seguintes sem editar o `tulipa-infra`.
3. **Gestão de segredos:**
   - **Escolhido:** Gerar senha aleatória fora do Git (sem `;`), gravar apenas em `~/stacks/mail/.env` (`chmod 600`) no `obizero` para as contas `lumen` e `hi@lumen.pink`, e exibi-la uma única vez na sessão interativa — nunca em arquivos, logs ou comentários do ticket.
   - **Descartado:** Reutilizar a credencial antiga ou persistir valores no ticket/repositório.

## Critérios de Aceitação
- `obizero/stacks/mail/compose.yaml` declara `LAUDA_BASIC_USERS=${LAUDA_BASIC_USERS}` sem default hardcoded e `obizero/stacks/mail/.env.example` documenta `LAUDA_BASIC_USERS=` vazio.
- `tests/mail/test_lauda_basic_users_env.sh` (com mutações) e os demais testes da stack `mail` passam.
- Em `https://lauda.lohn.in`: `POST /auth/login` e `PROPFIND /dav/addressbooks/` com a credencial antiga retornam `401`; com a nova senha retornam `200` e `207`; `GET /healthz` e `GET /mailboxes` (token de serviço) retornam `200`.
