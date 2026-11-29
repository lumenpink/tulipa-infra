#!/usr/bin/env bash
set -eo pipefail

echo "==> Running audio-bluetooth contract tests..."

INSTALL_SRC="$(dirname "$0")/../../obizero/install_tulipa.sh"

# Test 1: install_tulipa.sh must exist
if [ ! -f "$INSTALL_SRC" ]; then
    echo "FAIL: $INSTALL_SRC does not exist"
    exit 1
fi

# Test 2: Must be syntax-valid bash
bash -n "$INSTALL_SRC" || {
    echo "FAIL: $INSTALL_SRC syntax error"
    exit 1
}

# Test 3: install_tulipa.sh must install libspa-0.2-bluetooth in base dependencies
if ! grep -q "libspa-0.2-bluetooth" "$INSTALL_SRC"; then
    echo "FAIL: install_tulipa.sh does not contain libspa-0.2-bluetooth dependency"
    exit 1
fi

echo "SUCCESS: All audio-bluetooth tests passed!"
