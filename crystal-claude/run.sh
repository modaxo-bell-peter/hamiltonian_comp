#!/bin/sh
# Builds the program if needed, then runs it with the given arguments.
set -eu
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
bin="$dir/bin/route"

if [ ! -x "$bin" ] || [ -n "$(find "$dir/src" -newer "$bin")" ]; then
  mkdir -p "$dir/bin"
  crystal build --release -o "$bin" "$dir/src/main.cr" >&2
fi

exec "$bin" "$@"
