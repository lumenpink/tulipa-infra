# Especificação Técnica: Planejamento e Migração do Repositório para o Codeberg

- **Ticket**: [#21](https://github.com/lumenpink/baquara/issues/21)
- **Status**: Descomissionado / Obsoleto (Substituído pela Forja Independente gambi.2lp.in no Ticket #50)
- **Data**: 2026-10-16
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Como parte da estratégia de autonomia digital e unificação de ecossistema do Baquara Homelab, o repositório de infraestrutura `baquara` (`baquara-infra`), atualmente hospedado no GitHub sob a conta `lumenpink/baquara`, deve ser migrado para o **Codeberg** sob a conta `lumenpink/baquara-infra`.

O ticket [#21](https://github.com/lumenpink/baquara/issues/21) estabelece os seguintes requisitos:
1. **Preservação Integral de Histórico e Tags**: Todas as branches e tags Git devem ser mantidas intactas.
2. **Preservação e Paridade de Tickets (#1..#N)**: Todas as issues, comentários, pull requests, marcos e labels devem ser importados pelo motor de migração do Forgejo mantendo estritamente a mesma numeração histórica original.
3. **Privacidade e Confidencialidade**: O novo repositório deve ser criado como estritamente **privado** (`"private": true`).
4. **Reconfiguração de Remotes**: O remote `origin` local deve ser atualizado para o Codeberg (`ssh://git@codeberg.org/lumenpink/baquara-infra.git`), mantendo opcionalmente o GitHub como remote secundário (`github`).

---

## 2. Contrato Técnico da API de Migração do Codeberg

A migração é realizada através da API REST nativa do Forgejo/Codeberg (`POST https://codeberg.org/api/v1/repos/migrate`).

### 2.1 Payload da Requisição
```json
{
  "clone_addr": "https://github.com/lumenpink/baquara.git",
  "auth_token": "${GH_TOKEN}",
  "service": "github",
  "repo_name": "baquara-infra",
  "repo_owner": "lumenpink",
  "private": true,
  "mirror": false,
  "issues": true,
  "pull_requests": true,
  "milestones": true,
  "labels": true,
  "releases": true,
  "wiki": true,
  "description": "Repositório canônico e declarativo de infraestrutura do cluster Baquara Homelab"
}
```

### 2.2 Requisitos de Autenticação
- **Origem (GitHub)**: Token PAT com escopo `repo` (obtido dinamicamente via `gh auth token`).
- **Destino (Codeberg)**: Token de API do Codeberg com escopo `repo:write` (obtido da configuração do CLI `tea` em `~/.config/tea/config.yml`).

---

## 3. Procedimento Operacional de Transição

### 3.1 Script de Disparo (`scripts/migrate_to_codeberg.sh`)
O script realiza as seguintes etapas de forma segura e idempotente:
1. Extrai o token do GitHub via `gh auth token`.
2. Extrai o token do Codeberg a partir de `~/.config/tea/config.yml`.
3. Valida a conectividade e ausência prévia do repositório no Codeberg.
4. Dispara a chamada de migração via `curl` para `https://codeberg.org/api/v1/repos/migrate`.
5. Valida o retorno `HTTP 201 Created` e aguarda a indexação inicial do Forgejo.

### 3.2 Transição dos Remotes Locais
Após a confirmação da migração:
```bash
# Renomear origin atual para github
git remote rename origin github

# Adicionar novo origin apontando para o Codeberg via SSH
git remote add origin ssh://git@codeberg.org/lumenpink/baquara-infra.git

# Definir upstream padrão para a branch main
git push --set-upstream origin main
```

---

## 4. Critérios de Verificação Automatizada (Testes)
- [x] O script de migração `scripts/migrate_to_codeberg.sh` deve existir e ter permissão de execução.
- [x] O payload de migração deve conter obrigatoriamente `"private": true` para garantir confidencialidade.
- [x] O payload deve habilitar explicitamente `"issues": true` e `"pull_requests": true` para paridade de tickets.
- [x] O serviço de origem deve ser configurado como `"service": "github"`.
- [x] O repositório de destino deve ser formalmente nomeado como `baquara-infra`.
- [x] Testes de mutação rejeitando migrações públicas ou sem importação de tickets devem ser validados.
- [x] Conformidade Gosplan no `cccp check --strict`.
