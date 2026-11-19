# Especificação Técnica #94: Remover internal_net Inexistente do Compose de Storage no Obitwo

## 1. Contexto e Motivação
Durante o deploy da stack SFTPGo WebDAV no nó `obitwo` (#91), foi declarada a rede Docker externa `internal_net` no arquivo `obitwo/stacks/storage/compose.yml`. No entanto, `internal_net` é uma rede restrita ao nó central `obizero`. No `obitwo`, a única rede externa compartilhada configurada para o proxy reverso e os serviços locais é a `public_net`. A presença da declaração de `internal_net` impede o `docker compose up -d` de iniciar sem erro no nó `obitwo`.

## 2. Árvore de Decisões (Contexto para Natasha)
- **Por que remover `internal_net` em vez de criá-la no `obitwo`?**
  A Natasha ao revisar as redes dos nós notará que cada nó possui topologia de rede adequada ao seu propósito: `obizero` concentra serviços internos de backend que conversam exclusivamente via `internal_net`. No `obitwo`, todos os serviços que se comunicam entre si e com o Caddy Edge utilizam `public_net` ou bindings diretos de loopback/Tailscale (`100.90.43.39`). Criar uma rede `internal_net` vazia no `obitwo` apenas para satisfazer um resíduo de configuração seria um artifício desnecessário e geraria confusão operacional.
- **Quais serviços no `obitwo` precisam alcançar o SFTPGo?**
  Apenas dois consumidores interagem com o SFTPGo:
  1. O `caddy_edge` (para o WebDAV público em `zotero.2lp.in:443`), que já está conectado na rede `public_net`.
  2. O `tatupeba`, que consome os arquivos diretamente através da montagem de volume local (`/zotero_storage:ro` apontando para `../storage/data/zotero`), sem necessitar de tráfego de rede TCP/IP com o container.
  Portanto, a `public_net` é estritamente necessária e suficiente para o serviço.

## 3. Critérios de Aceite
1. O arquivo `obitwo/stacks/storage/compose.yml` não deve conter referências à rede `internal_net` (nem sob `services.webdav.networks` nem sob o bloco raiz `networks`).
2. O serviço `webdav` deve permanecer exclusivamente conectado à rede `public_net`.
3. O script de teste de infraestrutura `tests/infra/test_obitwo_storage_stack.sh` deve validar que `internal_net` não está presente no compose do storage do `obitwo`.
4. Os testes de mutação devem validar a garantia da ausência dessa declaração.

## 4. Resultados do Quality Gate (Fase 8)
- `tests/infra/test_obitwo_storage_stack.sh`: Aprovado (todos os testes estáticos e mutantes eliminados com sucesso).
- `bash -n tests/infra/test_obitwo_storage_stack.sh`: Sintaxe bash validada com sucesso.

---

## 5. Fechamento (Fase 9)
- **Status:** Concluído / Fechado (closes #94).
