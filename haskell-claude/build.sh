#!/bin/sh
# Compile the program into build/route.  Only GHC's bundled packages are used.
set -e
cd -- "$(dirname -- "$0")"
mkdir -p build/obj
ghc --make -v0 -package-env - -O2 -threaded -Wall -fno-omit-yields \
    -with-rtsopts="-A16m -qg" \
    -outputdir build/obj -o build/route main.hs loader.hs solver.hs >&2
