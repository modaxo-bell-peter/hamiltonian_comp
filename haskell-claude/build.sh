#!/usr/bin/env bash
# Build the program (default) or the tests ("build.sh test") into ./build.
# Compiler messages go to stderr so that they never mix with program output.
set -euo pipefail
cd "$(dirname "$0")"

# GHC finds a module by its file name, so `Loader` needs a `Loader.hs`. The task
# wants the file called `loader.hs`; a link in the build directory bridges that.
mkdir -p build/modules
ln -sfn ../../src/loader.hs build/modules/Loader.hs

flags=(-O2 -Wall -isrc -ibuild/modules)
if [[ ${1:-} == test ]]; then
  ghc "${flags[@]}" -itest -outputdir build/test-obj -o build/tests test/Tests.hs >&2
else
  ghc "${flags[@]}" -outputdir build/obj -o build/tour src/Main.hs >&2
fi
