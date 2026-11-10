# Especificação Técnica — Ticket #29: Descomissionamento do Watchtower e Saneamento de Composes

**Norma de Referência:** GOST 1.5.0  
**Perfil:** Lumen (`https://gostlumen.2lp.in/profile.md`)  
**Data:** 2026-10-20  
**Status:** Aprovado / Em Implementação  

---

## 1. Contexto & Motivação

O serviço **Watchtower** atuava como agente autônomo para atualização de imagens Docker em `obizero`. Com a adoção da Seção 9 do perfil Lumen (Continuous Deployment Independente de Servidores via Forgejo Runner com healthcheck e rollback síncrono), o Watchtower torna-se tecnicamente obsoleto e contraproducente:
1. Elimina polling desnecessário contra o Docker Hub.
2. Elimina a necessidade de expor webhooks HTTP para recarregar containers.
3. Transfere a responsabilidade de deploy determinístico para o Forgejo Runner, que possui acesso direto ao Docker socket do nó local.

---

## 2. Requisitos de Execução

### 2.1 Saneamento dos Manifestos Docker Compose
- Remover o bloco do serviço `watchtower` em `obizero/stacks/infra/compose.yml`.
- Remover o rótulo `com.centurylinklabs.watchtower.enable=true` de:
  - `obizero/stacks/lacraia/compose.yml`
  - `obizero/stacks/resenha/compose.yml`
  - `obizero/stacks/mail/compose.yml`

### 2.2 Descomissionamento em Tempo de Execução no Host
- Parada e remoção do container `watchtower` no Docker daemon de `obizero`:
  `docker stop watchtower && docker rm watchtower`

### 2.3 Elevação Normativa
- Atualizar `GOSTVER` para `1.5.0`.
- Recompilar `.gost/GOST.md` via `cccp profile assemble`.
