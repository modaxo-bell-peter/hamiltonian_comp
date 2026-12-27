#!/usr/bin/env bash
# Builds the program if it is out of date, then runs it with the given arguments.
set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# One thread gets a build without Crystal's multithreading runtime, which would
# otherwise start a monitor thread. More threads get the multithreaded build.
# The program itself validates the arguments.
threads=1
previous=
for arg in "$@"; do
  [[ $previous == --threads ]] && threads=$arg
  [[ $arg == --threads=* ]] && threads=${arg#--threads=}
  previous=$arg
done
if [[ $threads =~ ^\+?0*([2-9]|[1-9][0-9]+)$ ]]; then
  binary="$dir/bin/route-mt"
  flags=()
else
  binary="$dir/bin/route"
  flags=(-Dwithout_mt)
fi

if [[ ! -x $binary || -n $(find "$dir/src" "$dir/run.sh" "$dir/toolchain.sh" -newer "$binary" -print -quit) ]]; then
  mkdir -p "$dir/bin"
  source "$dir/toolchain.sh"
  crystal build --release --no-debug ${flags[@]+"${flags[@]}"} -o "$binary" "$dir/src/main.cr" >&2
fi

# The garbage collector would otherwise start a marking thread per core, even
# for a single-threaded search.
export GC_MARKERS=1
exec "$binary" "$@"
