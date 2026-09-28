FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /etc/ishcondidim /var/lib/ishcondidim/keys /var/lib/ishcondidim/peers

COPY ishcondidim /usr/local/bin/ishcondidim
RUN chmod +x /usr/local/bin/ishcondidim

EXPOSE 8898

CMD ["/usr/local/bin/ishcondidim", "--config", "/etc/ishcondidim/ishcondidim.toml"]
