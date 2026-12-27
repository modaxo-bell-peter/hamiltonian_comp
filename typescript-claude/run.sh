#!/usr/bin/env bash
# Installs the compiler if needed, builds, and runs the program with the given arguments.
set -euo pipefail
dir="$(cd "$(dirname "$0")" && pwd)"
# Build output goes to stderr so that stdout holds only the program's output.
(
  cd "$dir"
  [ -x node_modules/.bin/tsc ] || npm ci --no-audit --no-fund
  npm run --silent build
) >&2
exec node "$dir/dist/src/main.js" "$@"
