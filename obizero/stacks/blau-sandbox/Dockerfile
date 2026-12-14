FROM debian:13-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      apt-transport-https \
      build-essential \
      ca-certificates \
      curl \
      git \
      gnupg \
      libssl-dev \
      lsb-release \
      pkg-config \
      sqlite3 \
      tmux && \
    curl -fsSL https://packages.sury.org/php/apt.gpg -o /usr/share/keyrings/debsuryorg-archive-keyring.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/debsuryorg-archive-keyring.gpg] https://packages.sury.org/php/ $(lsb_release -sc) main" \
      > /etc/apt/sources.list.d/php.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
      php8.5-cli \
      php8.5-curl \
      php8.5-mbstring \
      php8.5-sqlite3 \
      php8.5-xml && \
    rm -rf /var/lib/apt/lists/* && \
    useradd -m -u 1000 -s /bin/bash blau && \
    mkdir -p /home/blau/work /home/blau/.cargo/registry && \
    chown -R 1000:1000 /home/blau

USER 1000:1000
WORKDIR /home/blau/work

RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | \
    sh -s -- -y --profile default --default-toolchain stable

ENV PATH="/home/blau/.cargo/bin:${PATH}"

CMD ["sleep", "infinity"]
