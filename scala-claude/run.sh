#!/bin/sh
# Builds the program if its sources have changed, then runs it with the given arguments.
set -eu
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
jar="$dir/target/hamiltonian.jar"

if [ ! -f "$jar" ] || [ -n "$(find "$dir/project.scala" "$dir/loader.scala" "$dir/solver.scala" "$dir/main.scala" -newer "$jar")" ]; then
    mkdir -p "$dir/target"
    scala-cli --power package --server=false --assembly --force --quiet \
        --main-class hamiltonian -o "$jar" \
        "$dir/project.scala" "$dir/loader.scala" "$dir/solver.scala" "$dir/main.scala" >&2
fi

exec java -XX:+UseSerialGC -Dapp.dir="$dir" -jar "$jar" "$@"
