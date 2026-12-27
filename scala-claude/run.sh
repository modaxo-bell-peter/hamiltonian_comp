#!/usr/bin/env bash
# Builds (if needed) and runs the route finder. Requires scala-cli.
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export TOUR_DATA="$dir/states.json"
exec scala-cli run -q "$dir"/{project,loader,finder,cli,main}.scala -- "$@"
