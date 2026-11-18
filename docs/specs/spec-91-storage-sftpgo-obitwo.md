# Especificação Técnica #91: Stack Storage SFTPGo WebDAV no Obitwo para Zotero

## 1. Contexto e Motivação
O cofre Obsidian sincronizado com o Zotero via `tatupeba` necessita de acesso local aos arquivos PDF originais para fatiamento de imagens e renderização de anotações vetoriais (*ink* sobrepostas ao PDF). Para centralizar o repositório WebDAV do Zotero em infraestrutura controlada e torná-lo acessível tanto remotamente (desktop Zotero) quanto localmente (container `tatupeba`), provisionamos o serviço SFTPGo no nó `obitwo`.

## 2. Árvore de Decisões (Contexto para Natasha)
- **Por que SFTPGo em vez de Mocambo?**
  O Mocambo foi avaliado inicialmente, mas no estágio atual seu suporte direto a WebDAV de alta fidelidade para o cliente Zotero apresentou instabilidades. O SFTPGo (`drakkan/sftpgo`) já é uma solução validada no nó `obizero` para o mesmo protocolo, com suporte robusto a WebDAV nativo, controle fino de permissões e baixo consumo de memória.
- **Por que hospedar no nó `obitwo`?**
  O `obitwo` possui 16 GB livres de armazenamento e é o nó onde o `tatupeba` executa diretamente. Isso permite que os arquivos recebidos via WebDAV em `./data/zotero` sejam montados diretamente como volume local (`ro`) no container do `tatupeba`, dispensando montagens de rede lentas ou frágeis (NFS, SSHFS ou chamadas HTTP adicionais).
- **Por que isolar a porta WebAdmin (:8081) na Tailscale?**
  A interface web administrativa do SFTPGo permite criar usuários, configurar cotas e gerenciar o backend. Expô-la publicamente aumentaria a superfície de ataque. Portanto, a porta 8081 escuta estritamente no IP Tailscale do `obitwo` (`100.90.43.39`), mantendo apenas a porta WebDAV (:8080) roteada publicamente via Caddy Edge.
- **Por que Caddy Edge para `zotero.2lp.in`?**
  O `caddy_edge` no `obitwo` já cuida de certificados TLS automáticos (Let's Encrypt / ZeroSSL) e terminação HTTPS nas portas 80/443. Roteamos `zotero.2lp.in` para `webdav:8080` na rede `public_net`, com `max_size 500MB` no corpo de requisições.

## 3. Topologia e Componentes

```
[ Zotero Desktop / Web ]
           │
           ▼ (HTTPS / WebDAV)
   zotero.2lp.in
           │
           ▼
[ obitwo : Caddy Edge (:80/:443) ]
           │ (rede public_net)
           ▼
[ obitwo : SFTPGo WebDAV (:8080) ] ──── grava em ────► [ ./data/zotero/ ]
           │                                                    │
           │ (painel admin em 100.90.43.39:8081 via Tailscale)  │ (montado :ro)
                                                                ▼
                                                    [ obitwo : Tatupeba ]
```

1. **Stack `storage` no `obitwo` (`obitwo/stacks/storage/compose.yml`)**:
   - Imagem: `drakkan/sftpgo:latest`.
   - Nome do container: `webdav`.
   - Redes: `public_net` e `internal_net`.
   - Variáveis:
     - `SFTPGO_LOG_LEVEL=info`
     - `SFTPGO_HTTPD__BINDINGS__0__PORT=8081`
     - `SFTPGO_WEBDAVD__BINDINGS__0__PORT=8080`
     - `SFTPGO_WEBDAVD__BINDINGS__0__ENABLE_WEB_DAV=true`
   - Portas expostas:
     - `100.90.43.39:8081:8081` (Admin UI na Tailscale)
     - `127.0.0.1:1880:8080` (WebDAV local no host)
   - Volumes:
     - `./data/zotero:/srv/sftpgo/data`
     - `./data/sftpgo_db:/var/lib/sftpgo`

2. **Caddy Edge no `obitwo` (`obitwo/stacks/infra/static/caddy/Caddyfile`)**:
   - Vhost: `zotero.2lp.in`
   - Compressão: `zstd gzip`
   - Limite de corpo: `request_body { max_size 500MB }`
   - Proxy reverso: `reverse_proxy webdav:8080`

3. **Split DNS no `obione` (`obione/stacks/dns/static/dnsmasq.conf`)**:
   - Entrada: `host-record=zotero.2lp.in,100.90.43.39,fd7a:115c:a1e0::aa34:2b28`

4. **Integração no `tatupeba` (`obitwo/stacks/tatupeba/compose.yml`)**:
   - Mapear volume: `- ../storage/data/zotero:/zotero_storage:ro`
   - Garantir uso da imagem `lumenpink/tatupeba:latest`.

## 4. Critérios de Aceitação
- `obitwo/stacks/storage/compose.yml` existe e declara o serviço `sftpgo` com imagem `drakkan/sftpgo:latest`.
- O container conecta-se à rede `public_net`.
- O arquivo `obitwo/stacks/infra/static/caddy/Caddyfile` contém a diretiva `zotero.2lp.in` apontando para `webdav:8080`.
- O arquivo `obione/stacks/dns/static/dnsmasq.conf` possui a resolução interna de `zotero.2lp.in`.
- O `compose.yml` do `tatupeba` no `obitwo` monta o volume `/zotero_storage:ro`.
- Teste automatizado de infraestrutura `tests/infra/test_obitwo_storage_stack.sh` passa com 100% de sucesso.
