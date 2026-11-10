#!/usr/bin/env bash

# Módulo centralizado de detecção de ambiente (Debian/Linux vs Termux/Android)

is_termux() {
    if [ -n "${TERMUX_VERSION:-}" ] || [ "$(uname -o 2>/dev/null)" = "Android" ]; then
        return 0
    else
        return 1
    fi
}

if is_termux; then
    IS_TERMUX=true
else
    IS_TERMUX=false
fi
