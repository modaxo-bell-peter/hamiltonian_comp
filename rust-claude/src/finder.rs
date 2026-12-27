//! Finds a Hamiltonian path from a given start region.
//!
//! A depth-first search over bitsets. At every step the unvisited regions
//! (plus the current one) must still be coverable by a path starting here,
//! which requires their block-cut tree to be a simple path with the current
//! region at one end. This rejects disconnected remainders, competing dead
//! ends and bottlenecks early. Moves are tried fewest-onward-exits first, and
//! failed (visited, current) states are remembered.
//!
//! The search is generic over the bitset type, so it is compiled separately for
//! maps of up to 64 regions, up to 128, and any larger size.

use std::collections::HashSet;
use std::fmt;
use std::hash::Hash;

use crate::loader::Map;

#[derive(Debug, PartialEq, Eq)]
pub enum FindError {
    UnknownRegion(String),
    DuplicateRegion(String),
    StartNotIncluded(String),
}

impl fmt::Display for FindError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            FindError::UnknownRegion(c) => write!(f, "unknown region '{c}'"),
            FindError::DuplicateRegion(c) => write!(f, "region '{c}' is listed twice"),
            FindError::StartNotIncluded(c) => {
                write!(f, "start region '{c}' is not among the regions to visit")
            }
        }
    }
}

impl std::error::Error for FindError {}

/// Finds a route from `start` visiting each of `regions` (every region in the
/// map if `None`) exactly once, only crossing borders between them.
/// Returns `Ok(None)` if there is no such route.
pub fn find_route<'a>(
    map: &'a Map,
    start: &str,
    regions: Option<&[String]>,
) -> Result<Option<Vec<&'a str>>, FindError> {
    let codes: Vec<&'a str> = match regions {
        None => map.keys().map(String::as_str).collect(),
        Some(list) => {
            let mut codes = Vec::with_capacity(list.len());
            for code in list {
                let (key, _) = map
                    .get_key_value(code)
                    .ok_or_else(|| FindError::UnknownRegion(code.clone()))?;
                codes.push(key.as_str());
            }
            codes.sort_unstable();
            if let Some(pair) = codes.windows(2).find(|p| p[0] == p[1]) {
                return Err(FindError::DuplicateRegion(pair[0].to_string()));
            }
            codes
        }
    };
    if !map.contains_key(start) {
        return Err(FindError::UnknownRegion(start.to_string()));
    }
    let start_index = codes
        .binary_search(&start)
        .map_err(|_| FindError::StartNotIncluded(start.to_string()))?;

    // Borders leading outside the chosen regions are dropped.
    let adjacency: Vec<Vec<usize>> = codes
        .iter()
        .map(|&code| {
            map[code]
                .borders
                .iter()
                .filter_map(|b| codes.binary_search(&b.as_str()).ok())
                .collect()
        })
        .collect();

    let path = match codes.len() {
        0..=64 => Search::<u64>::run(&adjacency, start_index),
        65..=128 => Search::<u128>::run(&adjacency, start_index),
        _ => Search::<Vec<u64>>::run(&adjacency, start_index),
    };
    Ok(path.map(|p| p.into_iter().map(|i| codes[i]).collect()))
}

trait Bits: Clone + Eq + Hash {
    fn empty(size: usize) -> Self;
    fn insert(&mut self, i: usize);
    fn remove(&mut self, i: usize);
    fn contains(&self, i: usize) -> bool;
    fn common_count(&self, other: &Self) -> u32;
    /// Calls `f` for each member of both sets, in increasing order.
    fn for_common(&self, other: &Self, f: impl FnMut(usize));
}

macro_rules! integer_bits {
    ($t:ty) => {
        impl Bits for $t {
            fn empty(_: usize) -> Self {
                0
            }
            fn insert(&mut self, i: usize) {
                *self |= 1 << i;
            }
            fn remove(&mut self, i: usize) {
                *self &= !(1 << i);
            }
            fn contains(&self, i: usize) -> bool {
                *self >> i & 1 != 0
            }
            fn common_count(&self, other: &Self) -> u32 {
                (self & other).count_ones()
            }
            fn for_common(&self, other: &Self, mut f: impl FnMut(usize)) {
                let mut rest = self & other;
                while rest != 0 {
                    f(rest.trailing_zeros() as usize);
                    rest &= rest - 1;
                }
            }
        }
    };
}
integer_bits!(u64);
integer_bits!(u128);

impl Bits for Vec<u64> {
    fn empty(size: usize) -> Self {
        vec![0; size.div_ceil(64)]
    }
    fn insert(&mut self, i: usize) {
        self[i / 64].insert(i % 64);
    }
    fn remove(&mut self, i: usize) {
        self[i / 64].remove(i % 64);
    }
    fn contains(&self, i: usize) -> bool {
        self[i / 64].contains(i % 64)
    }
    fn common_count(&self, other: &Self) -> u32 {
        self.iter().zip(other).map(|(a, b)| a.common_count(b)).sum()
    }
    fn for_common(&self, other: &Self, mut f: impl FnMut(usize)) {
        for (word, (a, b)) in self.iter().zip(other).enumerate() {
            a.for_common(b, |i| f(word * 64 + i));
        }
    }
}

/// Bounds the memory used by the table of failed states.
const MEMO_LIMIT: usize = 1 << 21;

struct Search<B> {
    neighbours: Vec<B>,
    unvisited: B,
    path: Vec<usize>,
    failed: HashSet<(B, usize)>,
    // Scratch space for the depth-first numbering in `feasible`.
    order: Vec<u32>,
    clock: u32,
    end_blocks: u32,
}

impl<B: Bits> Search<B> {
    fn run(adjacency: &[Vec<usize>], start: usize) -> Option<Vec<usize>> {
        let n = adjacency.len();
        let mut unvisited = B::empty(n);
        (0..n).for_each(|i| unvisited.insert(i));
        unvisited.remove(start);
        let neighbours = adjacency
            .iter()
            .map(|list| {
                let mut set = B::empty(n);
                list.iter().for_each(|&i| set.insert(i));
                set
            })
            .collect();
        let mut search = Search {
            neighbours,
            unvisited,
            path: vec![start],
            failed: HashSet::new(),
            order: vec![0; n],
            clock: 0,
            end_blocks: 0,
        };
        search.extend(start).then_some(search.path)
    }

    fn extend(&mut self, current: usize) -> bool {
        let n = self.order.len();
        if self.path.len() == n {
            return true;
        }
        let key = (self.unvisited.clone(), current);
        if self.failed.contains(&key) {
            return false;
        }
        if self.feasible(current) {
            let mut moves = Vec::new();
            self.neighbours[current].for_common(&self.unvisited, |next| {
                let exits = self.neighbours[next].common_count(&self.unvisited);
                moves.push((exits, next));
            });
            moves.sort_unstable();
            for (_, next) in moves {
                self.unvisited.remove(next);
                self.path.push(next);
                if self.extend(next) {
                    return true;
                }
                self.path.pop();
                self.unvisited.insert(next);
            }
        }
        if self.failed.len() < MEMO_LIMIT {
            self.failed.insert(key);
        }
        false
    }

    /// Necessary conditions for a path from `current` to cover all unvisited
    /// regions: they are all reachable, and the biconnected blocks form a chain
    /// which starts at `current`.
    fn feasible(&mut self, current: usize) -> bool {
        self.order.fill(0);
        self.order[current] = 1;
        self.clock = 1;
        self.end_blocks = 0;

        let mut first = None;
        self.neighbours[current].for_common(&self.unvisited, |i| {
            first.get_or_insert(i);
        });
        let Some(first) = first else { return false };
        self.visit(first, current);

        // Everything must be reached through this one branch (otherwise
        // `current` separates two parts and only one of them can be covered),
        // and only one block may be a dead end.
        self.clock as usize == self.order.len() - self.path.len() + 1 && self.end_blocks <= 1
    }

    /// Tarjan's articulation point search. Returns the lowest number reachable
    /// from the subtree at `v`, and whether that subtree contains a whole block
    /// hanging from a cut vertex.
    fn visit(&mut self, v: usize, parent: usize) -> (u32, bool) {
        self.clock += 1;
        let number = self.clock;
        self.order[v] = number;
        let mut low = number;
        let mut separated = false;

        // `current` (the root) is no longer unvisited, but is part of the graph.
        // Its only tree edge is to the first vertex; others are back edges.
        let root = self.path[self.path.len() - 1];
        if v != root && parent != root && self.neighbours[v].contains(root) {
            low = 1;
        }

        let neighbours = self.neighbours[v].clone();
        neighbours.for_common(&self.unvisited.clone(), |next| {
            if self.order[next] == 0 {
                let (child_low, child_separated) = self.visit(next, v);
                low = low.min(child_low);
                separated |= child_separated;
                if child_low >= number {
                    // `v` cuts this child's subtree off. It is a dead end if
                    // no further block hangs below it.
                    if !child_separated {
                        self.end_blocks += 1;
                    }
                    separated = true;
                }
            } else if next != parent {
                low = low.min(self.order[next]);
            }
        });
        (low, separated)
    }
}
