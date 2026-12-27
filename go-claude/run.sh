#!/bin/sh
# Builds the program, then runs it with all the arguments given to this script.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
go -C "$dir" build -o "$dir/hamiltonian" .
exec "$dir/hamiltonian" "$@"
