#!/usr/bin/env bash
# TESTE: forgejo-runner com force_pull: true (#135)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CFG="$REPO_ROOT/obizero/stacks/forgejo-runner/config.yaml.example"

grep -qE '^\s*force_pull:\s*true\b' "$CFG"
echo "OK: config.yaml.example define force_pull: true"
