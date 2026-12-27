#!/usr/bin/env bash
# Runs the tests.
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export TOUR_DATA="$dir/states.json"
exec scala-cli run -q "$dir"/{project,loader,finder,cli}.scala "$dir/tests/tests.scala" \
  --main-class tour.runTests
