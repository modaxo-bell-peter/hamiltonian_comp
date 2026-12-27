#!/bin/sh
# Builds the program and runs it, passing on all arguments.
set -eu
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
javac -d "$dir/build/main" "$dir"/*.java
exec java -Dstates.default="$dir/states.json" -cp "$dir/build/main" Main "$@"
