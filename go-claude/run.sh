#!/bin/sh
# Build (if needed) and run; all arguments are passed to the program.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
(cd "$dir" && go build -o tour .)
exec "$dir/tour" "$@"
