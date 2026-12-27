#!/bin/sh
# Build and run the tests.
set -e
cd -- "$(dirname -- "$0")"
./build.sh
mkdir -p build/test
ghc --make -v0 -package-env - -O2 -threaded -rtsopts -Wall -outputdir build/test \
    -o build/tests tests/tests.hs loader.hs solver.hs
exec ./build/tests +RTS -N4
