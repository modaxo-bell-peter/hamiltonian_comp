#!/usr/bin/env bash
# Build (installing the TypeScript compiler on first use) and run the route finder.
set -euo pipefail

dir="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"

# Build messages go to stderr so that stdout holds only the program's output.
if [[ ! -x "$dir/node_modules/.bin/tsc" ]]; then
    (cd "$dir" && npm ci --no-audit --no-fund) >&2
fi
"$dir/node_modules/.bin/tsc" -p "$dir" >&2

exec node "$dir/build/src/main.js" "$@"
