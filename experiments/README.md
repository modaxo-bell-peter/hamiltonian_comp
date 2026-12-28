# Why are the Go and Rust versions slower than expected?

The hand-written Go (`go/hamiltonian.go`) and Rust (`rust/hamiltonian/src/main.rs`) versions take about
32 ms, against 9 to 14 ms for Dart, C#, Crystal, Scala and TypeScript. These variants test whether
handling the state names as strings is the cause. Every variant uses the same algorithm and the same
search order as the original; only the data representation changes.

The search makes 253,112 recursive calls (`go/count_calls.go`).

## Go (each file is a copy of `go/hamiltonian.go` with changes)

| File | What it changes | Time |
|---|---|---|
| `count_calls.go` | Original, plus a call counter | 22 to 50 ms |
| `integer_ids.go` | States are integer ids; visited is a `[]bool` | 0.8 to 1.3 ms |

Run with `go run experiments/go/<file>`.

## Rust (each file replaces `rust/hamiltonian/src/main.rs`)

| File | What it changes | Time |
|---|---|---|
| (original) | `VecDeque<String>` visited list, `HashMap<String, Node>` | 31 to 41 ms |
| `str_visited.rs` | Visited list holds `&str`, so no allocation per call | 35 to 45 ms |
| `int_graph_string_scan.rs` | Integer adjacency; visited check still scans strings | 35 to 38 ms |
| `string_hash_no_scan.rs` | String-keyed hash map for visited; no list scan | 21 to 35 ms |
| `integer_ids.rs` | Integer ids; visited is a `Vec<bool>` | 1.2 to 2.1 ms |

To try one: copy it over `rust/hamiltonian/src/main.rs` in a scratch copy of the project, then
`cargo build --release` and run `./target/release/hamiltonian` a few times (the time is printed last).

## Reading the results

Removing the per-call allocation, the string scan, or the string hashing on its own leaves Rust slow.
Replacing the strings with integers makes both languages about 25 times faster. The cost is the
string-based design as a whole. Times are single-process wall-clock figures on an Intel Core Ultra 7
256V (December 2026), so treat them as approximate. Dart, C# and TypeScript also use strings, and these
experiments don't explain why theirs are cheaper.
