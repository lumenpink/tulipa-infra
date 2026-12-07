# Changelog

## [Unreleased]

### Bug Fixes
  - (forgejo) configurar rotacao json-file e FORGEJO__log__LEVEL=Warn no compose (closes #110)
  - (watchdog) respeitar paradas manuais via docker events/label/marcador em media-watchdog.sh (closes #109)
  - (obitwo) expurgar internal_net de storage compose (closes #94)
  - (ci) cobrir testes da raiz de tests na execucao da esteira do forgejo (closes #90)
  - (tests) expurgar caminho legado baquara-infra e alinhar gostver em teste do watchtower (closes #89)
  - (ci) adicionar retentativas com backoff no download de workflows em teste de auditoria (closes #88)
  - (infra) purgar redes e volumes do runner e sanar race condition (closes #54)
  - (runner) migrar sccache para ssd ext4 com teto de 20g (closes #70)

### Features
  - (stacks) provisionar stack gossnabd e rota caddy no obizero (closes #87)
  - (installers) consolidar suite workstation install-i3 no tulipa-infra (closes #76)
  - (scripts) auditar e incorporar utilitarios do repo scripts (closes #75)
  - (forgejo) mover banco sqlite para o ssd e manter repositorios no hd2 (closes #73)
  - (media) delegar autenticacao da stack arr para o authelia sso (closes #80)
  - (media) adicionar readarr e audiobookshelf a stack de midia (closes #72)
  - (resenha) migrar porta para 3035 sanando conflito de bind com a forja (closes #77)
  - (ci) alinhar testes de cache e runner com persistencia no hd2 (closes #69)
  - (mail) descartar bad headers no amavis para prevenir bounces de remetente vazio no smtp2go (closes #63)
  - (infra) prevencao de corrida no boot e travas de namespace no automount (closes #63)
  - (mail) qualificar formalmente Contratos de TI no cabecalho do template lumenlohn (closes #58)
  - (mail) refinar layout e blindagem regulatoria do template pericial (closes #57)
  - (test) isolar checagens ativas de producao no host local (#49)
  - (test) hermetizar validacao de caddyfile e dnsmasq via stdin (#47)
  - (infra) baixar workflows canonicos diretamente na auditoria cruzada (#46)
  - (ci) hermetizar teste de backup do forgejo com fixture sqlite (#45)
  - (ci) compatibilidade mawk nos testes de healthcheck (closes #42)
  - (theme) aplicar semaforo vivo e bypass de cache para esteiras (closes #34)
  - (theme) restaurar semaforo de acoes e ano 2024 no rodape (closes #34)
  - (ci) remover campo permissions incompativel com forgejo no ecossistema (closes #36)
  - (mail) corrigir placeholder de injecao no hackawaii (closes #41)
  - (mail) restaurar master user dovecot e configurar fail2ban (closes #39)
  - (ci) corrigir esteiras de gost e gost-ci (closes #37)
  - (caddy) declarar vhost lauda.lohn.in e roteamento no obizero (closes #24)

### Removed
  - (infra) expurgar dockge de todas as instancias e dashboards (closes #78)
  - (meta) remover script e teste obsoletos de migracao para o codeberg (#50)
  - (infra) descomissionar watchtower e sanear manifestos docker compose (closes #29)
  - (joaju) descomissionar instancia do joaju na borda (obitwo) e rota do caddy (ref #16)
  - (obione) remover servico dockge e rotas associadas do obione (closes #9)
  - (infra) remover servico obsoleto web-terminal (WeTTY) do obizero (closes #8)

### Documentation
  - (governance) sanear termos de dominacao e soberania alinhando a cooperacao horizontal (closes #79)

### Refactor
  - (core) renomear baquara-infra para tulipa-infra e expurgar referencias legadas (closes #74)

### Features
  - (media) adicionar readarr e audiobookshelf na stack de midia, caddy e dashboard (closes #72)
  - (infra) implantar sccache-prune com teto preventivo e janela lru (closes #68)
  - (infra) incluir bazarr no monitoramento do media-manager e hd-recovery (closes #67)
  - (media) adicionar bazarr com proxy reverso e landing page (closes #66)
  - (infra) desacoplar hd-recovery e media-manager entre hd1 e hd2 (closes #65)
  - (media) auto-pause do unmanic durante reproducao no jellyfin e tuning de io (closes #64)
  - (infra) resiliencia do media-manager, hd-recovery sem pull e watchdog do sccache (closes #62)
  - (infra) implantar stack mocambo-server no obizero e proxy reverso no obitwo (closes #61)
  - (obione) implantar stack micro-relay lacraia e vhost lacraia-relay (closes #60)
  - (mail) configurar dominio lumenlohn.com.br e template pericial no papeli (closes #56)
  - (infra) rotina resiliente de automount, reparo ntfs e recovery de jobs (closes #51)
  - (biruta) integrar stack biruta, vhost caddy e autenticacao authelia (#48)
  - (mail) integrar template fixo hackawaii no papeli (closes #40)
  - (crates) implantar pull-through cache para crates.io no obizero (closes #38)
  - (theme) aplicar identidade de oficina mecanica e tema gambi (closes #34)
  - (forge) renomear forge para gambi.2lp.in sem manter dominio legado (closes #33)
  - (runner) persistir cache de dependencias e compilacao rust no hd1 (closes #35)
  - (stacks) elevar timeout da resenha e fuxico para 90s e registrar template do runner (closes #31)
  - (meta) planejar migracao do repositorio e tickets para o codeberg (closes #21)
  - (arch) avaliar integracao e arvore unica de instaladores (closes #11)
  - (ai) redefinir stack de ia, gateway de rotas predefinidas e biometria (closes #22)
  - (joaju) reconciliar e consolidar joaju e kroki no obizero com rota vpn_only (closes #16) (ref #15)
  - (lacraia) modularizar stack e adicionar rota no caddy (closes #14)
  - (forgejo) modularizar stack e roteamento de borda com resiliencia (closes #13)
  - (obione) criar pagina generica de status com protecao por obscuridade (closes #10)
  - (mail-relay) implementar suporte autocontido a TLS no Postfix do obione via Caddy Edge (closes #5)
  - (dns) implementar split-horizon com wildcard e ipv6 no obione (closes #7)
  - (mail) elevar limite de tamanho de e-mails para 100MB no Postfix e Dovecot (closes #6)
  - (media) add mangarr.lohn.in alias and update media landing page with Komga and Mangarr
  - (media) enable true Authelia SSO for arr stack and add Suwayomi + Komga manga pipeline
  - (ai) expor porta local 11434 para Ollama e adicionar script pull-models
  - (home) deploy home stack with Authelia OIDC, Wyoming voice pipeline, Paperless-ngx
  - (ai,mail,media) implantar stack de IA com GPU, isolar QuickSync e aplicar hardening de relay
  - (mail,sso) implement transparent SSO for SnappyMail and update milter configs
  - (obitwo) adicionar stack tatupeba para sincronizacao zotero (#5)
  - (obizero) implantar docker-mailserver com milters papeli e ishcondidim (#4)
  - (obitwo) modularizar stacks em composicoes atomicas no dockge (#3)
  - (meta) gerar card oficial de opengraph e banner social (closes #1)
  - (scripts) add baquara_tags and install_docker utility scripts
  - (stacks) parameterize authelia configs and add homepage dashboard widgets
  - (infra) atualizar instalador e configurar serviços de autenticação, DNS e dashboard
  - (install) adicionar tema visual dark mode ao whiptail
  - (baquara) adiciona bootstrap automatico do Technitium DNS e utilitario baquara-dns
  - (auth) adicionar bootstrapping automatico de usuarios no LLDAP
  - (install) adiciona suporte a senha configuravel para o Technitium DNS
  - (infra) adiciona suporte a Authelia SSO nos Caddyfiles
  - (infra) migrar gerenciamento para Dockge e atualizar painel da homepage
  - (install) otimização do script de instalação do Baquara
  - (infra) adiciona stack de rastreamento com OwnTracks e Mosquitto
  - (storage) migrar servidor WebDAV do bytemark para SFTPGo

### Bug Fixes
  - (mail) qualificar formalmente Contratos de TI no cabecalho do template lumenlohn (closes #58)
  - (mail) refinar layout e blindagem regulatoria do template pericial (closes #57)
  - (media) restabelecer otimizador de transcodificacao unmanic (closes #20)
  - (media) restabelecer pipeline de leitura e manga no obizero (closes #19)
  - (media) restabelecer e alinhar pipeline arr no obizero (closes #18)
  - (media) auditar e restabelecer jellyfin e qbittorrent no obizero (closes #17)
  - (blog) corrigir healthcheck do container indieinabox_cron no obitwo (closes #12)
  - (home) remove auth_oidc YAML block — migrado para UI do HA
  - (home) remove deprecated http: YAML block from configuration.yaml
  - (mail-relay) restringir envsubst para preservar variaveis internas postfix (#3)
  - (baquara) corrige fluxo de entrada do nome do host no modo interativo
fix headscale derp file
fix install sunshine
fix install offline headscale
fix command
fix internal
fix
fix
fix
fix

## Previous Releases

