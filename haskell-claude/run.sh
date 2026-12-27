#!/bin/sh
# Build (if needed) and run.  All arguments are passed to the program.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
"$dir/build.sh"
# A --file given by the caller comes later and so takes precedence.
exec "$dir/build/route" --file "$dir/states.json" "$@"
