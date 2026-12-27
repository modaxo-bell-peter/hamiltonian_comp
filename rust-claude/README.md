# Hamiltonian path in Rust

```sh
./run.sh                        # from the District of Columbia, one thread
./run.sh --threads 4
./run.sh --start me             # another start region
./run.sh --regions md,va,wv --start md
./run.sh --file other.json      # default: states.json in this directory
cargo test --release
```

`--regions` limits the route to the listed regions and the borders between them.
The one dependency is `serde_json`, as Rust's standard library cannot read JSON.

| File | Contents |
| --- | --- |
| `src/loader.rs` | reading, validating and restricting the map |
| `src/solver.rs` | the route finder |
| `src/main.rs` | options, timing and output |
| `tests/` | loader, solver and command-line tests |

## Algorithm

Depth-first search over fixed-width bit sets. A branch is abandoned unless the
block-cut tree of what is left forms a single chain starting at the current
region, which any Hamiltonian path requires. The most constrained neighbour is
tried first, and failed states are remembered.

## Threads

With `--threads N` above 1, the search first tries 2,000 nodes on the calling
thread. Only if that is not enough does it split the search tree into subtrees
and share them among up to N threads (never more than the machine's cores).
The supplied map from `wdc` is solved within the first stage, so extra threads
make no difference to it: starting them would take longer than the search.
The tests force the parallel stage to check it.

## Limits

At most 1024 regions. The problem is NP-complete: the pruning copes well with
this map, but a large map built to be awkward could take a very long time.
