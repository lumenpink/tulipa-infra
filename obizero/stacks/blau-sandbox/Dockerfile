FROM debian:bookworm-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      build-essential \
      ca-certificates \
      curl \
      git \
      jq \
      libssl-dev \
      pkg-config \
      php-cli \
      sqlite3 && \
    rm -rf /var/lib/apt/lists/* && \
    useradd -m -u 1000 -s /bin/bash blau && \
    mkdir -p /workspace /home/blau/.cargo/registry && \
    chown -R 1000:1000 /workspace /home/blau

USER 1000:1000
WORKDIR /workspace

RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | \
    sh -s -- -y --profile minimal --default-toolchain stable

ENV PATH="/home/blau/.cargo/bin:${PATH}"

CMD ["sleep", "infinity"]
