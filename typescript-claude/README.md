# Hamiltonian tour, TypeScript

    ./run.sh [--threads N] [--start CODE] [--regions A,B,C] [--file PATH]
    npm test        # after the first ./run.sh (or npm ci)

Needs Node 22 or later. The first run uses `npm ci` to fetch the TypeScript
compiler and Node's type declarations; there are no runtime dependencies.

## Layout

- `src/loader.ts` reads and validates the map.
- `src/solver.ts` is the depth-first search, pruned by checking that the blocks of
  the unvisited graph still form a chain.
- `src/parallel.ts`, `src/worker.ts` share the search among worker threads.
- `src/main.ts` is the command line.
- `tests/` holds the tests.

## Timing

Each of the 10 runs times one search, including building the solver. Loading the
map and starting worker threads are excluded. V8's own background threads
(compiler, garbage collector) exist even with `--threads 1`.

With more than one thread, which valid route is printed may vary. The supplied
problem is so small that passing messages to workers costs more than the search,
so one thread is fastest. Hard cases do benefit: two region subsets taking about
300 ms on one thread took 43-52 ms on eight (8-core machine).
