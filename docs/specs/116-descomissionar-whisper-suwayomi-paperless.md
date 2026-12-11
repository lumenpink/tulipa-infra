# Spec #116: Descomissionamento de `aendub` (Faster-Whisper), `suwayomi` (Tachidesk) e `docs` (Paperless-ngx)

- **Ticket:** `#116`
- **Branch:** `feat/116-descomissionar-whisper-suwayomi-paperless`
- **Nó:** `obizero`

## 1. Contexto e Árvore de Decisões

Em 11/12/2026, o nó `obizero` (15 GiB RAM, SSD SATA único `sda` para `/` e swap) apresentou saturação severa de I/O (`%iowait` > 70%, `dm-0` em 100% util) e ~8,2 GiB de swap ocupado. Os maiores consumidores ociosos em swap eram `wyoming_faster_whisper` (`aendub`, ~1,59 GiB), `suwayomi`/`tachidesk` (~548 MiB) e a stack `paperless-ngx` (`docs`: `celery` + `granian`, ~413 MiB), além do daemon de usuário `fluidsynth` (~489 MiB em swap e ~2,5% de CPU contínua).

### Alternativas avaliadas e descartadas
- **Apenas limitar memória (`mem_limit`) nos containers:** descartado porque os serviços estavam ociosos e sem uso previsto, e mesmo com limite continuariam competindo por RAM e empurrando páginas para o swap.
- **Remover `auth_cache` (Redis) ou `nheengatu` (Wyoming-Piper):** descartado porque `auth_cache` é compartilhado com Authelia/sessões e `nheengatu` (TTS) foi mantido em operação.
- **Remover `GRALHA_WHISPER_BEAM_SIZE` em `obizero/stacks/gralha/compose.yaml`:** descartado porque pertence ao serviço `gralha`, não ao container `aendub`.

### Decisão
1. Remover `aendub` e `docs` de `obizero/stacks/home/compose.yaml`.
2. Remover `suwayomi` de `obizero/stacks/media/compose.yaml` (mantendo `komga` e `flaresolverr`).
3. Remover rotas `mangarr`/`suwayomi` e `docs` de `obizero/stacks/infra/static/caddy/Caddyfile`.
4. Remover entrada `Paperless` de `obizero/stacks/infra/static/homepage/services.yaml`.
5. Remover `suwayomi` dos healthchecks em `scripts/media-manager` e `scripts/hd-automount-recovery.sh`.
6. Remover `WHISPER_TAG` e `PAPERLESS_TAG` de `tulipa_tags.sh`.
7. Atualizar documentação (`obizero/stacks/ai/docs/STACK_AI_GPU_ARQUITETURA.md`) e testes (`tests/infra/test_obizero_ai_gateway_stack.sh` e `tests/media/test_manga_pipeline.sh`) para validar a ausência desses serviços.
8. No host `obizero`, `fluidsynth.service` foi parado, desabilitado e mascarado em escopo de usuário (`systemctl --user mask fluidsynth.service`).

## 2. Critérios de Aceitação
- [x] `obizero/stacks/home/compose.yaml` não declara `aendub` nem `docs`, e passa em `docker compose config`.
- [x] `obizero/stacks/media/compose.yaml` não declara `suwayomi`, mantém `komga` com `create_host_path: false`, e passa em `docker compose config`.
- [x] `obizero/stacks/infra/static/caddy/Caddyfile` não possui rotas para `suwayomi` ou `docs`, e passa em `caddy adapt`.
- [x] `scripts/media-manager` e `scripts/hd-automount-recovery.sh` não monitoram `suwayomi`.
- [x] `tests/infra/test_obizero_ai_gateway_stack.sh` e `tests/media/test_manga_pipeline.sh` passam integralmente.
