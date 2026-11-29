#!/usr/bin/env bash
set -eo pipefail

echo "==> Running nvim-resilient-ollama contract tests..."

DOTFILE_SRC="$(dirname "$0")/../../installers/client/common/configs/nvim/init.lua"

# Test 1: Canonical init.lua must exist
if [ ! -f "$DOTFILE_SRC" ]; then
    echo "FAIL: $DOTFILE_SRC does not exist"
    exit 1
fi

# Test 2: Must configure notify = false to suppress streaming popups
grep -q "notify = false" "$DOTFILE_SRC" || {
    echo "FAIL: $DOTFILE_SRC does not configure notify = false"
    exit 1
}

# Test 3: Must name provider as Ollama
grep -q 'name = "Ollama"' "$DOTFILE_SRC" || {
    echo "FAIL: $DOTFILE_SRC does not set provider name to Ollama"
    exit 1
}

# Test 4: Must set request_timeout to at least 15 seconds
grep -E -q 'request_timeout = (1[5-9]|[2-9][0-9])' "$DOTFILE_SRC" || {
    echo "FAIL: $DOTFILE_SRC does not set request_timeout >= 15"
    exit 1
}

# Test 5: Must configure debounce and throttle
grep -q "debounce = 500" "$DOTFILE_SRC" || {
    echo "FAIL: $DOTFILE_SRC does not configure debounce = 500"
    exit 1
}
grep -q "throttle = 1500" "$DOTFILE_SRC" || {
    echo "FAIL: $DOTFILE_SRC does not configure throttle = 1500"
    exit 1
}

echo "PASS: all nvim-resilient-ollama contract tests passed successfully."
