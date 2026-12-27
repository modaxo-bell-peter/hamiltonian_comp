#!/bin/sh
# Compiles and runs the test suite in tests/.
set -eu
cd -- "$(dirname -- "$0")"
exec scala-cli run --server=false --quiet --main-class runTests \
    project.scala loader.scala solver.scala main.scala tests/tests.scala
