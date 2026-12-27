#!/usr/bin/env bash
# Builds the program if it is missing or out of date, then runs it.
set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bin="$dir/bin/route"

if [[ ! -x "$bin" || -n "$(find "$dir/src" -newer "$bin" -print -quit)" ]]; then
  mkdir -p "$dir/bin"
  source "$dir/toolchain.sh"
  crystal build --release --no-debug --link-flags="$link_flags" -o "$bin" "$dir/src/main.cr" >&2
fi

exec "$bin" "$@"
