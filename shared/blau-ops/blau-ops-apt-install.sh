#!/usr/bin/env bash
# Helper root-owned para apt-install com nome de pacote validado (#123)
set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Uso: blau-ops-apt-install <pacote>" >&2
    exit 1
fi

PKG="$1"
if [[ ! "$PKG" =~ ^[a-z0-9][a-z0-9.+_-]{0,63}$ ]]; then
    echo "Nome de pacote invalido: $PKG" >&2
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive
exec /usr/bin/apt-get install -y -- "$PKG"
