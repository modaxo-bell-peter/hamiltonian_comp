#!/usr/bin/env bash
# Runs the specs against both builds, then checks run.sh and its thread use.
set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$dir/toolchain.sh"
cd "$dir"

crystal spec
crystal spec -Dwithout_mt

for args in "" "--threads 4" "--threads=4"; do
  # shellcheck disable=SC2086
  ./run.sh $args | tail -n 1 | grep -Eq '^Median time: [0-9]+\.[0-9]{2} ms$'
done

if command -v strace >/dev/null; then
  created=$(GC_MARKERS=1 strace -f -qq -e trace=clone,clone3 bin/route 2>&1 >/dev/null | grep -c 'clone3\?(' || true)
  [[ $created == 0 ]] || { echo "single-threaded run created $created threads" >&2; exit 1; }
fi
echo "all checks passed"
