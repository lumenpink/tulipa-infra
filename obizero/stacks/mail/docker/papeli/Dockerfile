FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Cria diretórios de trabalho e configuração
RUN mkdir -p /etc/papeli/templates

# Se um binário pré-compilado estiver presente no build context, copia diretamente
COPY papeli /usr/local/bin/papeli
RUN chmod +x /usr/local/bin/papeli

EXPOSE 8899

CMD ["/usr/local/bin/papeli", "--config", "/etc/papeli/papeli.toml"]
