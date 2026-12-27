#!/usr/bin/env bash
# Builds the program if the sources have changed, then runs it.
set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exe="$dir/build/tour"

if [[ ! -x "$exe" ]] ||
    [[ -n "$(find "$dir/bin" "$dir/lib" "$dir/pubspec.yaml" -newer "$exe" -print -quit)" ]]; then
    mkdir -p "$dir/build"
    # Build messages go to stderr so that stdout holds only the program's output.
    dart pub get --offline --directory "$dir" >&2
    dart compile exe "$dir/bin/main.dart" -o "$exe.$$" >&2
    mv "$exe.$$" "$exe"
fi

# A --data option given by the caller comes later, so it takes precedence.
exec "$exe" --data "$dir/states.json" "$@"
