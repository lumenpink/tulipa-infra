FROM gambi.2lp.in/lumen/mirror-debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    apt-cacher-ng \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /var/cache/apt-cacher-ng /var/log/apt-cacher-ng /run/apt-cacher-ng \
    && chown -R 1000:1000 /var/cache/apt-cacher-ng /var/log/apt-cacher-ng /run/apt-cacher-ng /etc/apt-cacher-ng

# Permitir túneis HTTPS transparentes e logs locais
RUN echo "PassThroughPattern: .*" >> /etc/apt-cacher-ng/acng.conf \
    && echo "LogDir: /var/log/apt-cacher-ng" >> /etc/apt-cacher-ng/acng.conf \
    && echo "PidFile: /run/apt-cacher-ng/pid" >> /etc/apt-cacher-ng/acng.conf

USER 1000:1000

EXPOSE 3142

ENTRYPOINT ["/usr/sbin/apt-cacher-ng", "-c", "/etc/apt-cacher-ng", "ForeGround=1"]
