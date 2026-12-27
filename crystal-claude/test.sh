#!/usr/bin/env bash
# Runs the test suite; arguments are passed to `crystal spec`.
set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$dir/toolchain.sh"
cd "$dir"
exec crystal spec --link-flags="$link_flags" "$@"
