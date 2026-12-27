# Hamiltonian tour, C++23

    ./run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--data FILE]
    make test

Needs `g++` with C++23 support and `make`; no third-party libraries.  `--start`
defaults to `wdc`.  `--regions` limits the tour to those regions and the borders
among them (the start must be in the list).  Up to 512 regions are supported.

| File | Contents |
|---|---|
| `loader.hpp/.cpp` | JSON parsing and map validation (C++ has no JSON library) |
| `solver.hpp/.cpp` | route finder |
| `main.cpp` | options, timing and output |
| `tests/` | unit tests (checked against brute force) and command-line tests |

## Algorithm

Depth-first backtracking over fixed-width bit sets, trying the most constrained
neighbour first.  A branch is cut if the unvisited regions are disconnected, or
their cut vertices show that no single path could cover them.  Failed
(position, unvisited) states are remembered.  The search is exhaustive, so
`No route exists` is a proof.

With `--threads N`, one thread first searches 2000 nodes, which solves the
supplied map; starting threads would only slow it down.  Harder inputs are split
into many subtrees shared among up to N workers.
