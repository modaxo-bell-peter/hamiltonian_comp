# Hamiltonian route, Python

Standard library only; developed on CPython 3.14.

    ./run.sh [--threads N] [--start CODE] [--regions a,b,c] [--map FILE]
    python3 -m unittest            # tests, run from this directory

| File | Contents |
| --- | --- |
| `loader.py` | reading and validating the map |
| `finder.py` | the search |
| `parallel.py` | the multi-process version |
| `main.py` | command line and timing |
| `tests/` | loader, search (checked against brute force) and command line |

## Algorithm

Depth-first search over sets held as bits of an `int`. A position is abandoned
unless the current region and those not yet visited form a chain of biconnected
blocks with the current region at one end (Tarjan's algorithm). Moves with the
fewest onward moves are tried first, and dead ends are remembered. The problem
is NP-complete, so some large maps will still take a very long time.

## Multiple cores

The global interpreter lock rules out threads, so `--threads N` uses `N` worker
processes. A search first runs in the main process for 2,000 positions, and only
then is split among the workers. The supplied map is solved well within that, so
**`--threads` does not make it faster**. On generated grid maps needing 0.5-4 s
on one core, 8 processes were usually 2-4 times faster.

With more than one thread the route may differ from the single-threaded one.
The workers are started before timing begins, as part of program start-up.
Workers do not share their memory of dead ends.
