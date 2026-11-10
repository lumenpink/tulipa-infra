# Especificação Técnica — Pull-Through Cache para crates.io no Obizero (#38)

- **ID do Ticket:** #38
- **Status:** Aprovado
- **Autora:** Lumen
- **Alinhamento:** GOST 1.5.0 (Shell / Infraestrutura)

## 1. Contexto & Motivação
A esteira de CI/CD (Forgejo Runner) e os ambientes de desenvolvimento no homelab compilam ferramentas em Rust com frequência. O download direto e repetido de índices e crates do `crates.io` consome largura de banda externa, expõe o pipeline a oscilações/quedas da conexão externa e não aproveita a autonomia de armazenamento local.
O objetivo é implantar um pull-through proxy cache transparente e offline-first (`ravenexp/crates-io-proxy`) no nó central `obizero` (stack `infra`), persistindo os pacotes baixados em disco secundário `/media/hd1/crates-cache` e servindo via Caddy sob o domínio `crates.2lp.in` e `crates.lohn.in`.

## 2. Requisitos de Arquitetura

### 2.1 Serviço Docker (`compose.yml`)
- **Serviço:** `crates-cache`
- **Imagem:** `ravenexp/crates-io-proxy:latest`
- **Container Name:** `crates-cache`
- **Restart:** `always`
- **Redes:** `internal_net` e `public_net`
- **Volume:** `/media/hd1/crates-cache:/var/cache/crates-io-proxy`
- **Variáveis de Ambiente:**
  - `CRATES_IO_PROXY_URL=https://crates.2lp.in/`
  - `CRATES_IO_PROXY_CACHE_DIR=/var/cache/crates-io-proxy`
  - `CRATES_IO_PROXY_CACHE_TTL=86400`

### 2.2 Roteamento Reverso no Caddy (`Caddyfile`)
- Vhosts: `crates.2lp.in, crates.{$DOMAIN:lohn.in}`
- Encaminhamento: `reverse_proxy crates-cache:3080`
- Sem restrições de bloqueio para permitir acesso transparente tanto de runners internos quanto de nós da malha.

### 2.3 Resolução DNS Split-Horizon (`dnsmasq.conf`)
- Registro em `obione/stacks/dns/static/dnsmasq.conf`:
  `host-record=crates.2lp.in,100.69.210.39,fd7a:115c:a1e0::b432:d227`

### 2.4 Configuração de Consumo nos Clientes Cargo
Para utilizar o cache nos projetos e na esteira de CI:
```toml
[source.crates-io]
replace-with = "sovereign-crates"

[source.sovereign-crates]
registry = "sparse+https://crates.2lp.in/"
```

## 3. Critérios de Aceitação
- Teste automatizado `tests/infra/test_obizero_crates_cache.sh` executado e aprovado com 100% de sucesso.
- Manifestos `compose.yml`, `Caddyfile` e `dnsmasq.conf` devidamente atualizados.
- Replicação e validação na stack em execução `/home/lumen/stacks/infra`.
