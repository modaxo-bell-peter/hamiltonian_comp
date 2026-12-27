#!/bin/sh
# Builds and runs the tests.
set -eu
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
rm -rf "$dir/build/test"
javac -Xlint:all -d "$dir/build/test" "$dir"/*.java "$dir"/tests/*.java
exec java -cp "$dir/build/test" Tests "$dir"
