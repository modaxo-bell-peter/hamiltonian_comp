#!/bin/sh
# Builds the program if necessary, then runs it with the given arguments.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
make -s -C "$dir" build/tour >&2
exec "$dir/build/tour" "$@"
