# Especificação: Injeção de no_proxy no Forgejo Runner (#59)

## 1. Contexto e Motivação
A configuração global do Forgejo Runner em `obizero/stacks/forgejo-runner/config.yaml.example` e na instância ativa `/home/lumen/stacks/forgejo-runner/config.yaml` injeta a variável de ambiente:
```yaml
-e http_proxy=http://172.17.0.1:3142
```
para acelerar downloads de pacotes Debian através do cache pull-through (`apt-cacher-ng`).

Contudo, na ausência de uma diretiva explícita de `no_proxy`/`NO_PROXY`, clientes HTTP executados durante as rotinas de teste e integração (como suítes de teste de integração que sobem servidores locais em portas efêmeras, ferramentas como `reqwest`, `curl`, `git` e interpretadores diversos) herdam `http_proxy` e redirecionam indevidamente conexões destinadas a `localhost`, `127.0.0.1` e domínios locais de infraestrutura para o proxy do APT, resultando em erros `HTTP 403 (confusing proxy mode / prohibited port)`.

## 2. Diretrizes Normativas
1. **Injeção Obrigatória no Runner:**
   A configuração `container.options` do Forgejo Runner deve injetar explicitamente:
   - `-e no_proxy=localhost,127.0.0.1,gambi.2lp.in,crates.2lp.in`
   - `-e NO_PROXY=localhost,127.0.0.1,gambi.2lp.in,crates.2lp.in`
2. **Cobertura de Casos:**
   Tanto a forma minúscula (`no_proxy`) quanto maiúscula (`NO_PROXY`) devem ser injetadas para garantir compatibilidade com toda a diversidade de bibliotecas e ferramentas do ecossistema.
3. **Escopo de Isenção:**
   - `localhost,127.0.0.1`: Garante que serviços e servidores de teste locais em qualquer porta efêmera operem sem interferência.
   - `gambi.2lp.in`: Forja Git e registro de pacotes local.
   - `crates.2lp.in`: Espelho local de crates do Cargo.

## 3. Critérios de Aceitação
- [x] O arquivo `obizero/stacks/forgejo-runner/config.yaml.example` deve conter `-e no_proxy=localhost,127.0.0.1,gambi.2lp.in,crates.2lp.in` e `-e NO_PROXY=localhost,127.0.0.1,gambi.2lp.in,crates.2lp.in`.
- [x] Teste automatizado `tests/infra/test_forgejo_runner_no_proxy.sh` verificando a presença e integridade dessas diretivas.
- [x] Teste de mutação demonstrando que a ausência de `127.0.0.1` ou a remoção de `no_proxy` gera falha imediata.
- [x] Atualização síncrona do arquivo de produção `/home/lumen/stacks/forgejo-runner/config.yaml` e reinício do contêiner do runner.
