//! Finds a Hamiltonian path from a given vertex of an undirected graph.
//!
//! Depth-first search over bit sets, with three things keeping it small:
//!
//! * A branch is cut unless the unvisited regions, together with the current
//!   one, have a block-cut tree that is a single chain starting at the current
//!   region. Any Hamiltonian path requires this; it rules out disconnected
//!   remainders, two dead ends, and pockets that cannot be left again.
//! * Neighbours with the fewest onward moves are tried first.
//! * Failed (unvisited set, current region) states are remembered.

use std::collections::HashSet;
use std::hash::Hash;
use std::sync::OnceLock;
use std::sync::atomic::{AtomicUsize, Ordering};

/// Largest graph accepted; also bounds the recursion depth.
pub const MAX_VERTICES: usize = 1024;

/// Search nodes tried on one thread before it is worth starting others.
pub const PROBE_NODES: u64 = 2_000;

const MEMO_LIMIT: usize = 1 << 20;
const SUBTREES_PER_THREAD: usize = 32;

/// A set of vertices held in `W` machine words.
#[derive(Clone, Copy, PartialEq, Eq, Hash)]
struct Bits<const W: usize>([u64; W]);

impl<const W: usize> Bits<W> {
    const EMPTY: Self = Bits([0; W]);

    fn insert(&mut self, v: usize) {
        self.0[v / 64] |= 1 << (v % 64);
    }

    fn remove(&mut self, v: usize) {
        self.0[v / 64] &= !(1 << (v % 64));
    }

    fn contains(&self, v: usize) -> bool {
        self.0[v / 64] & (1 << (v % 64)) != 0
    }

    fn len(&self) -> u32 {
        self.0.iter().map(|w| w.count_ones()).sum()
    }

    fn and(mut self, other: &Self) -> Self {
        for (a, b) in self.0.iter_mut().zip(&other.0) {
            *a &= b;
        }
        self
    }

    fn pop(&mut self) -> Option<usize> {
        for (i, w) in self.0.iter_mut().enumerate() {
            if *w != 0 {
                let bit = w.trailing_zeros() as usize;
                *w &= *w - 1;
                return Some(i * 64 + bit);
            }
        }
        None
    }
}

/// A partial path and the vertices it has not yet visited.
#[derive(Clone)]
struct Node<const W: usize> {
    path: Vec<usize>,
    unvisited: Bits<W>,
}

enum Outcome {
    Found,
    Exhausted,
    /// The node budget ran out or another thread finished first.
    Stopped,
}

struct Search<'a, const W: usize> {
    adj: &'a [Bits<W>],
    failed: HashSet<(Bits<W>, usize)>,
    nodes_left: u64,
    stop: Option<&'a OnceLock<Vec<usize>>>,
    // Scratch space for the depth-first numbering in `is_chain`.
    disc: Vec<u32>,
    low: Vec<u32>,
    scope: Bits<W>,
    clock: u32,
    last_cut: u32,
}

impl<'a, const W: usize> Search<'a, W> {
    fn new(adj: &'a [Bits<W>], nodes_left: u64, stop: Option<&'a OnceLock<Vec<usize>>>) -> Self {
        Search {
            adj,
            failed: HashSet::new(),
            nodes_left,
            stop,
            disc: vec![0; adj.len()],
            low: vec![0; adj.len()],
            scope: Bits::EMPTY,
            clock: 0,
            last_cut: 0,
        }
    }

    /// Whether the block-cut tree of `unvisited` plus `from` is a chain with
    /// `from` in an end block, and everything in it is reachable.
    fn is_chain(&mut self, from: usize, unvisited: Bits<W>) -> bool {
        let mut unseen = unvisited;
        self.scope = unvisited;
        self.scope.insert(from);
        self.clock = 0;
        self.last_cut = 0;
        self.number(from, &mut unseen) && unseen == Bits::EMPTY
    }

    /// Tarjan's low-link walk. A child that starts a new block must be an
    /// ancestor of the previous such child, so that the blocks nest in a line.
    fn number(&mut self, v: usize, unseen: &mut Bits<W>) -> bool {
        self.clock += 1;
        let entry = self.clock;
        self.disc[v] = entry;
        self.low[v] = entry;
        let adj = self.adj;
        // Neighbours already numbered give back edges.
        let mut near = adj[v];
        while let Some(u) = near.pop() {
            if unseen.contains(u) {
                unseen.remove(u);
                if !self.number(u, unseen) {
                    return false;
                }
                self.low[v] = self.low[v].min(self.low[u]);
                if self.low[u] >= entry {
                    let first = self.disc[u];
                    // Blocks finish deepest first. `u`'s subtree spans
                    // first..=clock and must contain the previous one.
                    if self.last_cut != 0 && !(first..=self.clock).contains(&self.last_cut) {
                        return false;
                    }
                    self.last_cut = first;
                }
            } else if self.scope.contains(u) && self.disc[u] < entry {
                self.low[v] = self.low[v].min(self.disc[u]);
            }
        }
        true
    }

    /// Unvisited neighbours of `v`, most constrained first.
    fn moves(&self, v: usize, unvisited: Bits<W>) -> Vec<usize> {
        let mut near = self.adj[v].and(&unvisited);
        let mut moves = Vec::with_capacity(near.len() as usize);
        while let Some(u) = near.pop() {
            moves.push(u);
        }
        moves.sort_by_key(|&u| self.adj[u].and(&unvisited).len());
        moves
    }

    fn extend(&mut self, node: &mut Node<W>) -> Outcome {
        if node.unvisited == Bits::EMPTY {
            return Outcome::Found;
        }
        if self.nodes_left == 0 || self.stop.is_some_and(|s| s.get().is_some()) {
            return Outcome::Stopped;
        }
        self.nodes_left -= 1;

        let here = node.path[node.path.len() - 1];
        let key = (node.unvisited, here);
        if self.failed.contains(&key) || !self.is_chain(here, node.unvisited) {
            return Outcome::Exhausted;
        }
        for next in self.moves(here, node.unvisited) {
            node.path.push(next);
            node.unvisited.remove(next);
            match self.extend(node) {
                Outcome::Exhausted => {}
                done => return done,
            }
            node.path.pop();
            node.unvisited.insert(next);
        }
        if self.failed.len() < MEMO_LIMIT {
            self.failed.insert(key);
        }
        Outcome::Exhausted
    }
}

/// Returns a path from `start` that visits every vertex exactly once, or
/// `None` if there is none. `borders` lists the neighbours of each vertex and
/// must be symmetric. With several threads, which path is returned may vary.
pub fn solve(
    borders: &[Vec<usize>],
    start: usize,
    threads: usize,
) -> Result<Option<Vec<usize>>, String> {
    solve_with_probe(borders, start, threads, PROBE_NODES)
}

/// [`solve`] with a chosen number of nodes to try before starting threads.
pub fn solve_with_probe(
    borders: &[Vec<usize>],
    start: usize,
    threads: usize,
    probe_nodes: u64,
) -> Result<Option<Vec<usize>>, String> {
    let n = borders.len();
    if start >= n {
        return Err(format!("start vertex {start} is not in the graph"));
    }
    let search = match n {
        0..=64 => run::<1>,
        65..=128 => run::<2>,
        129..=256 => run::<4>,
        257..=MAX_VERTICES => run::<16>,
        _ => {
            return Err(format!(
                "more than {MAX_VERTICES} regions are not supported"
            ));
        }
    };
    Ok(search(borders, start, threads.max(1), probe_nodes))
}

fn run<const W: usize>(
    borders: &[Vec<usize>],
    start: usize,
    threads: usize,
    probe_nodes: u64,
) -> Option<Vec<usize>> {
    let mut adj = vec![Bits::<W>::EMPTY; borders.len()];
    for (bits, neighbours) in adj.iter_mut().zip(borders) {
        for &u in neighbours {
            bits.insert(u);
        }
    }
    let mut unvisited = Bits::EMPTY;
    (0..borders.len()).for_each(|v| unvisited.insert(v));
    unvisited.remove(start);
    let root = Node {
        path: vec![start],
        unvisited,
    };

    // Most maps are solved well within the probe, sooner than threads start.
    let budget = if threads == 1 { u64::MAX } else { probe_nodes };
    let mut node = root.clone();
    match Search::new(&adj, budget, None).extend(&mut node) {
        Outcome::Found => Some(node.path),
        Outcome::Exhausted => None,
        Outcome::Stopped => parallel(&adj, root, threads),
    }
}

/// Splits the top of the search tree into subtrees and shares them out.
fn parallel<const W: usize>(adj: &[Bits<W>], root: Node<W>, threads: usize) -> Option<Vec<usize>> {
    let mut splitter = Search::new(adj, u64::MAX, None);
    let mut frontier = vec![root];
    while !frontier.is_empty() && frontier.len() < threads.saturating_mul(SUBTREES_PER_THREAD) {
        let mut deeper = Vec::new();
        for node in frontier {
            if node.unvisited == Bits::EMPTY {
                return Some(node.path);
            }
            let here = node.path[node.path.len() - 1];
            if !splitter.is_chain(here, node.unvisited) {
                continue;
            }
            for next in splitter.moves(here, node.unvisited) {
                let mut child = node.clone();
                child.path.push(next);
                child.unvisited.remove(next);
                deeper.push(child);
            }
        }
        frontier = deeper;
    }

    let found = OnceLock::new();
    let next_subtree = AtomicUsize::new(0);
    let work = || {
        let mut search = Search::new(adj, u64::MAX, Some(&found));
        while found.get().is_none() {
            let Some(subtree) = frontier.get(next_subtree.fetch_add(1, Ordering::Relaxed)) else {
                break;
            };
            let mut node = subtree.clone();
            if let Outcome::Found = search.extend(&mut node) {
                // Losing the race is fine: any path will do.
                let _ = found.set(node.path);
            }
        }
    };
    std::thread::scope(|scope| {
        // The calling thread is one of the workers.
        for _ in 1..threads.min(frontier.len()) {
            scope.spawn(work);
        }
        work();
    });
    found.into_inner()
}
