# Especificação Técnica: Delegação de Autenticação da Stack Arr para o Authelia SSO

- **Ticket**: [#80](https://gambi.2lp.in/lumen/baquara-infra/issues/80)
- **Status**: Concluído / Validado
- **Data**: 2026-11-10
- **Autoria**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

Na arquitetura de segurança do nó `obizero`, todas as rotas externas da stack de mídia (Radarr, Sonarr, Readarr, Prowlarr) são expostas via Caddy com o snippet `authelia_auth` (Forward Auth), que exige sessão ativa no Authelia com autenticação de dois fatores sobre a Tailscale VPN (`vpn_only`).

Entretanto, as aplicações Servarr (Radarr v5+, Sonarr v4+, Readarr e Prowlarr) descontinuaram o método `<AuthenticationMethod>None</AuthenticationMethod>`. Quando configuradas com `None`, disparam um assistente inicial bloqueante de segurança ("Authentication Required"), exigindo recriação de credenciais e cadastro de redes locais a cada acesso limpo.

Para eliminar telas de login duplicadas e assistentes redundantes, a autenticação da interface web deve ser delegada integralmente ao Authelia através do método nativo `<AuthenticationMethod>External</AuthenticationMethod>`, reforçado por variáveis de ambiente nos manifestos Compose para imunizar o ambiente contra sobrescritas em disco.

---

## 2. Contrato Técnico e Mudanças

### 2.1 Manifestos Docker Compose (`obizero/stacks/media/compose.yml`)

Injetar variáveis de ambiente nos serviços da família Servarr:
- `radarr`:
  ```yaml
  environment:
    - RADARR__AUTH__METHOD=External
    - RADARR__AUTH__REQUIRED=DisabledForLocalAddresses
  ```
- `sonarr`:
  ```yaml
  environment:
    - SONARR__AUTH__METHOD=External
    - SONARR__AUTH__REQUIRED=DisabledForLocalAddresses
  ```
- `readarr`:
  ```yaml
  environment:
    - READARR__AUTH__METHOD=External
    - READARR__AUTH__REQUIRED=DisabledForLocalAddresses
  ```
- `prowlarr`:
  ```yaml
  environment:
    - PROWLARR__AUTH__METHOD=External
    - PROWLARR__AUTH__REQUIRED=DisabledForLocalAddresses
  ```

### 2.2 Arquivos de Configuração (`config.xml`)

Padronizar os arquivos `config.xml` em cada serviço:
- `AuthenticationMethod`: `External`
- `AuthenticationRequired`: `DisabledForLocalAddresses`

### 2.3 Comunicação Inter-serviços

A comunicação interna (ex.: Prowlarr ↔ Radarr/Sonarr/Readarr) continuará operando diretamente através da rede Docker `media_net` utilizando o cabeçalho `X-Api-Key` de cada aplicação, sem interceptação do proxy reverso ou do Authelia.

---

## 3. Critérios de Aceite e Verificação

1. **Compose Validado**: As variáveis de ambiente `*_AUTH__METHOD=External` devem estar declaradas para `radarr`, `sonarr`, `readarr` e `prowlarr` em `obizero/stacks/media/compose.yml`.
2. **Arquivos XML Padronizados**: Os arquivos `config.xml` locais no host devem conter `<AuthenticationMethod>External</AuthenticationMethod>`.
3. **Sem Telas de Pré-configuração**: Ao requisitar a rota principal dos serviços através do Caddy com sessão Authelia ativa, o painel deve carregar diretamente sem solicitar cadastro ou login duplicado.
4. **Comunicação de API Preservada**: Chamadas com API Key válida na rede interna continuam retornando HTTP 200.
