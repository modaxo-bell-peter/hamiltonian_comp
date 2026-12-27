#!/usr/bin/env bash
set -euo pipefail
dir="$(dirname "$(readlink -f "$0")")"
"$dir/build.sh"
exec "$dir/build/tour" "$@"
