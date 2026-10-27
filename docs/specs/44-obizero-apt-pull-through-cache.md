# Especificação Técnica — Pull-Through Cache APT (.deb) no Obizero (#44)

- **ID do Ticket:** #44
- **Status:** Aprovado
- **Autora:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
A esteira de CI/CD (Forgejo Runner) e compilação de imagens de containers (`gost-ci`) realizam frequentemente o download de pacotes Debian (`.deb`) via `apt-get`. Instabilidades transitórias nos espelhos externos (`deb.debian.org`) causaram interrupções nos pipelines.
Para garantir resiliência, imunidade a oscilações externas e soberania local, foi implantado um pull-through proxy cache transparente com `apt-cacher-ng` no nó `obizero` (stack `infra`), persistindo os pacotes baixados no disco secundário `/media/hd1/apt-cache` e servindo localmente e via Caddy sob o domínio `apt.2lp.in` e `apt.lohn.in`.

## 2. Requisitos de Arquitetura

### 2.1 Serviço Docker (`compose.yml`)
- **Serviço:** `apt-cache`
- **Build / Imagem:** `./apt-cache` / `gambi.2lp.in/lumen/apt-cache:latest`
- **Container Name:** `apt-cache`
- **Restart:** `always` (com suporte a reconexão automática caso o HD seja desconectado)
- **User:** `1000:1000` (alinhado às permissões NTFS-3G de `/media/hd1`)
- **Portas:** `3142:3142`
- **Redes:** `internal_net` e `public_net`
- **Volume:** `/media/hd1/apt-cache:/var/cache/apt-cacher-ng:rw`

### 2.2 Roteamento Reverso no Caddy (`Caddyfile`)
- Vhosts: `apt.2lp.in, apt.{$DOMAIN:lohn.in}`
- Restrição: `import vpn_only`
- Encaminhamento: `reverse_proxy apt-cache:3142`

### 2.3 Consumo na CI e Clientes APT
- Via injeção global no Forgejo Runner (`obizero/stacks/forgejo-runner/config.yaml`):
  `-e http_proxy=http://172.17.0.1:3142`
  Todos os repositórios e containers que executam no runner herdam o proxy automaticamente a nível de host.
- Ou via configuração explícita do APT:
  `Acquire::http::Proxy "http://172.17.0.1:3142";`

## 3. Critérios de Aceitação
- Teste automatizado `tests/infra/test_obizero_apt_cache.sh` executado e aprovado com 100% de sucesso.
- Manifestos `compose.yml`, `Caddyfile`, `Dockerfile` e `config.yaml.example` do runner devidamente sincronizados.
- Teste de mutação verificando sensibilidade contra remoção de configuração crítica.
