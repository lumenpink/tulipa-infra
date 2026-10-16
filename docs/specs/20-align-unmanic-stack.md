# Especificação Técnica: Restabelecimento do Otimizador de Transcodificação Unmanic no Obizero

- **Ticket**: [#20](https://github.com/lumenpink/baquara/issues/20)
- **Status**: Concluído / Validado
- **Data**: 2026-10-16
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

O **Unmanic** é o otimizador e gerenciador automatizado de pós-processamento e transcodificação de bibliotecas de mídia do homelab Baquara no nó `obizero`. Sua função é padronizar codecs (como conversão para H.265/HEVC ou AV1) e otimizar faixas de áudio e legendas, liberando espaço em disco e garantindo compatibilidade direta para Direct Play no Jellyfin sem sobrecarga de CPU.

O ticket [#20](https://github.com/lumenpink/baquara/issues/20) estabelece os seguintes requisitos:
1. **Aceleração de Hardware por GPU (Intel QuickSync / VAAPI)**:
   - Configuração do dispositivo `/dev/dri/renderD128` exposto ao container.
   - Associação ao grupo de vídeo/renderização `992` do host (`group_add: ["992"]`).
2. **Auditoria de Armazenamento e Binds**:
   - Volume de biblioteca apontando para `/media/hd1/mediacenter_data/media` montado em `/library`.
   - Diretiva de resiliência `create_host_path: false` para evitar criação acidental de pastas falsas na raiz caso o HD seja desconectado.
   - Volume temporário de cache `/tmp/unmanic:/tmp/unmanic` para operações de I/O em alta velocidade durante a transcodificação.
3. **Isolamento de Rede e Proxy Reverso Caddy**:
   - Associação à rede interna `media_net`.
   - Subdomínio `unmanic.{$DOMAIN:lohn.in}` no Caddyfile do `obizero` com `import vpn_only` direcionando para `unmanic:8888`.

---

## 2. Contrato Técnico da Stack

### 2.1 Docker Compose (`obizero/stacks/media/compose.yml`)
- **Serviço (`unmanic`)**:
  - Imagem: `josh5/unmanic:latest`
  - Container name: `unmanic`
  - Restart: `unless-stopped`
  - Variáveis de ambiente:
    - `PUID=1000`
    - `PGID=1000`
    - `TZ=America/Sao_Paulo`
  - Devices:
    - `/dev/dri/renderD128:/dev/dri/renderD128`
  - Group add:
    - `"992"`
  - Volumes:
    - `./config/unmanic:/config`
    - Bind protegido: `source: /media/hd1/mediacenter_data/media`, `target: /library`, `create_host_path: false`
    - `/tmp/unmanic:/tmp/unmanic`
  - Portas: `"8888:8888"`
  - Redes: `media_net`

### 2.2 Roteamento Caddy (`obizero/stacks/infra/static/caddy/Caddyfile`)
```caddy
unmanic.{$DOMAIN:lohn.in} {
	import vpn_only
	reverse_proxy unmanic:8888
}
```

---

## 3. Critérios de Verificação Automatizada (Testes)
- [x] O arquivo `obizero/stacks/media/compose.yml` deve declarar o serviço `unmanic` com a imagem `josh5/unmanic:latest`.
- [x] O serviço deve mapear a porta `8888:8888` e pertencer à rede `media_net`.
- [x] O dispositivo de aceleração `/dev/dri/renderD128` e o grupo `992` devem estar configurados.
- [x] O bind da biblioteca `/library` deve apontar para `/media/hd1/mediacenter_data/media` com `create_host_path: false`.
- [x] O volume temporário `/tmp/unmanic` deve estar montado.
- [x] A rota `unmanic.{$DOMAIN:lohn.in}` deve estar declarada no Caddyfile com `import vpn_only`.
- [x] Validações sintáticas via `docker compose config` e `caddy adapt` devem passar com sucesso.
- [x] Testes de mutação rejeitando falta de aceleração de hardware e ausência de binds protegidos devem ser validados.
