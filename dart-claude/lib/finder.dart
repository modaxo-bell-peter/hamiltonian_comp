/// Finds a Hamiltonian path from a given start by pruned depth-first search.
///
/// A set of regions is held in one native 64-bit integer (bit `i` is region
/// `i`), so set operations are single instructions. This limits a search to 64
/// regions and relies on native integers (not compilation to JavaScript).
///
/// The search is exhaustive: the pruning only discards partial routes that
/// cannot be completed, so a `null` result proves that no route exists.
library;

import 'dart:typed_data';

const maxRegions = 64;

/// Bound on remembered dead ends, to keep memory use in check.
const _maxMemo = 1 << 21;

/// Returns the region indices in visiting order, or `null` if there is no route.
/// `neighbours[i]` holds the regions bordering region `i`; borders are mutual.
List<int>? findRoute(List<Set<int>> neighbours, int start) {
  final n = neighbours.length;
  if (n > maxRegions) {
    throw ArgumentError('at most $maxRegions regions are supported, got $n');
  }
  RangeError.checkValidIndex(start, neighbours, 'start');
  return _Search(neighbours).run(start);
}

/// Index of the only set bit of [bit].
int _index(int bit) => bit < 0 ? 63 : bit.bitLength - 1;

int _count(int x) {
  x -= (x >>> 1) & 0x5555555555555555;
  x = (x & 0x3333333333333333) + ((x >>> 2) & 0x3333333333333333);
  x = (x + (x >>> 4)) & 0x0f0f0f0f0f0f0f0f;
  return (x * 0x0101010101010101) >>> 56;
}

class _Search {
  _Search(List<Set<int>> neighbours)
      : n = neighbours.length,
        adjacent = Int64List(neighbours.length),
        route = Int32List(neighbours.length),
        order = Int32List(neighbours.length * neighbours.length),
        score = Int32List(neighbours.length * neighbours.length),
        found = Int32List(neighbours.length),
        failed = List.generate(neighbours.length, (_) => <int>{}) {
    for (var i = 0; i < n; i++) {
      for (final j in neighbours[i]) {
        adjacent[i] |= 1 << j;
      }
    }
  }

  final int n;
  final Int64List adjacent;
  final Int32List route;

  /// Candidate next steps and their scores, one row of length [n] per depth.
  final Int32List order, score;

  /// Depth-first discovery number of each region, used by [_lowLink].
  final Int32List found;

  /// `failed[at]` holds the unvisited sets known to be impossible from `at`.
  final List<Set<int>> failed;
  var memoSize = 0;

  var seen = 0;
  var clock = 0;
  var splits = false;

  List<int>? run(int start) {
    final all = n == 64 ? -1 : (1 << n) - 1;
    route[0] = start;
    return _extend(start, all & ~(1 << start), 1) ? route.toList() : null;
  }

  /// Completes the route, currently ending at [at], through all of [unvisited].
  bool _extend(int at, int unvisited, int depth) {
    if (unvisited == 0) return true;
    if (failed[at].contains(unvisited) || !_feasible(at, unvisited)) {
      return false;
    }

    // Try the most constrained neighbours first (Warnsdorff's rule).
    final row = depth * n;
    var size = 0;
    for (var rest = adjacent[at] & unvisited; rest != 0; rest &= rest - 1) {
      final next = _index(rest & -rest);
      final onward = _count(adjacent[next] & unvisited);
      var slot = row + size++;
      while (slot > row && score[slot - 1] > onward) {
        score[slot] = score[slot - 1];
        order[slot] = order[slot - 1];
        slot--;
      }
      score[slot] = onward;
      order[slot] = next;
    }

    for (var slot = row; slot < row + size; slot++) {
      final next = order[slot];
      route[depth] = next;
      if (_extend(next, unvisited & ~(1 << next), depth + 1)) return true;
    }

    if (memoSize < _maxMemo) {
      failed[at].add(unvisited);
      memoSize++;
    }
    return false;
  }

  /// Checks conditions every completion must satisfy.
  bool _feasible(int at, int unvisited) {
    final open = unvisited | (1 << at);

    // A region with a single open neighbour can only be the end of the route.
    var ends = 0;
    for (var rest = unvisited; rest != 0; rest &= rest - 1) {
      final links = adjacent[_index(rest & -rest)] & open;
      if (links & (links - 1) == 0 && ++ends > 1) return false;
    }

    // A path starting at `at` stays connected when `at` is removed, and falls
    // into at most two pieces when any other region is removed.
    seen = 0;
    clock = 0;
    splits = false;
    _lowLink(at, open, true);
    return !splits && seen == open;
  }

  /// Tarjan's articulation point search. Returns the earliest discovery number
  /// reachable from the subtree at [v], and sets [splits] if removing some
  /// region would break the path condition above.
  int _lowLink(int v, int open, bool isRoot) {
    seen |= 1 << v;
    final own = found[v] = clock++;
    var low = own;
    var cut = 0; // Subtrees that would be cut off by removing v.
    for (var rest = adjacent[v] & open; rest != 0; rest &= rest - 1) {
      final bit = rest & -rest;
      final w = _index(bit);
      if (seen & bit == 0) {
        final below = _lowLink(w, open, false);
        if (below < low) low = below;
        if (below >= own) cut++;
      } else if (found[w] < low) {
        low = found[w];
      }
    }
    // The root has no piece "above" it, any other region has one.
    if (cut > 1) splits = true;
    return low;
  }
}
