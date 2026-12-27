#!/bin/sh
# Builds (if needed) and runs the route finder. All arguments go to the program.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

(cd "$dir" && MIX_ENV=prod mix compile >&2)

# The VM sizes its thread pools at boot, so read --threads here as well.
# The program itself validates the value.
threads=1
prev=
for arg in "$@"; do
  case $arg in
    --threads=*) threads=${arg#--threads=} ;;
    *) if [ "$prev" = --threads ]; then threads=$arg; fi ;;
  esac
  prev=$arg
done
case $threads in
  '' | *[!0-9]* | 0*) threads=1 ;;
esac
cores=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN)
if [ "$threads" -gt "$cores" ]; then threads=$cores; fi

# One scheduler per thread, and no busy-waiting on idle schedulers.
flags="+S $threads:$threads +SDcpu $threads:$threads +SDio 1 +sbwt none +sbwtdcpu none +sbwtdio none"

STATES_FILE=${STATES_FILE:-$dir/states.json} \
  exec elixir --erl "$flags" -pa "$dir/_build/prod/lib/hamiltonian/ebin" \
  -e 'Hamiltonian.CLI.main(System.argv())' -- "$@"
