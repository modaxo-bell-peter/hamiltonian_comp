#!/bin/sh
# Builds the escript and runs it with the given arguments.
set -e
dir=$(cd "$(dirname "$0")" && pwd)

# Build messages go to stderr so that stdout holds only the program's output.
(cd "$dir" && MIX_ENV=prod mix escript.build) >&2

exec "$dir/tour" "$@"
