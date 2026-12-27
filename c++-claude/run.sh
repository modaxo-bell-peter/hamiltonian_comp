#!/bin/sh
# Builds if needed, then runs.  Works from any directory.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
make -s -C "$dir" build/tour >&2
# A later --data in "$@" overrides this one.
exec "$dir/build/tour" --data "$dir/states.json" "$@"
