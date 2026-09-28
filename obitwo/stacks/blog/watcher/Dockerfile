FROM alpine:3.20

# 1. Instalação de pacotes necessários
RUN apk add --no-cache bash git curl findutils rclone openssh-client

# 2. Prepara diretórios e permissões para UID 1000
RUN mkdir -p /config /logs /repo && \
    chown -R 1000:1000 /config /logs /repo

# 3. Copia o entrypoint
COPY --chown=1000:1000 entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

WORKDIR /content

# HOME definido em /config garante que ferramentas (git, rclone, ssh)
# achem seus arquivos de ponto (.gitconfig, .rclone.conf) com permissão de escrita
ENV CONFIG_DIR=/config \
    LOGS_DIR=/logs \
    CONTENT_DIR=/content \
    HOME=/config

USER 1000:1000

ENTRYPOINT ["/entrypoint.sh"]
