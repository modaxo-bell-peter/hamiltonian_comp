#!/bin/sh
# Compiles to native code if needed, then runs with the given arguments.
set -eu
dir=$(cd "$(dirname "$0")" && pwd)
exe=$dir/build/route

if [ ! -x "$exe" ] || [ -n "$(find "$dir/bin" "$dir/lib" -newer "$exe")" ]; then
    mkdir -p "$dir/build"
    # Build messages go to stderr so that stdout holds only the program's output.
    dart compile exe "$dir/bin/main.dart" -o "$exe.$$" >&2
    mv "$exe.$$" "$exe"
fi

# A later --file from the caller replaces this one.
exec "$exe" --file "$dir/states.json" "$@"
