/// Depth-first search for a path that visits every region exactly once.
library;

import 'dart:typed_data';

import 'loader.dart';

/// Searches one [RegionMap]. All working storage is allocated once, up front,
/// so the search itself creates no garbage.
class Finder {
  Finder(RegionMap map)
    : _borders = map.borders,
      _n = map.length,
      _path = Int32List(map.length),
      _visited = Uint8List(map.length),
      _order = Int32List(map.length),
      _low = Int32List(map.length),
      _moves = List.generate(map.length, (i) => Int32List(map.length)),
      _scores = Int32List(map.length);

  final List<Int32List> _borders;
  final int _n;
  final Int32List _path;
  final Uint8List _visited;
  final List<Int32List> _moves; // candidate moves, one buffer per depth
  final Int32List _scores;

  // State of the feasibility check.
  final Int32List _order; // depth-first visiting order, 0 = not yet seen
  final Int32List _low;
  int _head = 0;
  int _seen = 0;
  int _blocks = 0;
  int _leaves = 0;
  int _headChildren = 0;

  /// Completes [prefix], a non-empty walk along borders with no repeats.
  /// Returns the full route, or null if this prefix cannot be completed.
  List<int>? solve(List<int> prefix) {
    _load(prefix);
    return _extend(prefix.length) ? _path.toList() : null;
  }

  /// The one-step extensions of [prefix] worth searching, most promising first.
  /// [prefix] must be shorter than the map.
  List<List<int>> branches(List<int> prefix) {
    _load(prefix);
    final head = prefix.last;
    if (!_feasible(head, _n - prefix.length)) return const [];
    final moves = _moves[prefix.length - 1];
    final count = _collectMoves(head, moves);
    return [
      for (var i = 0; i < count; i++) [...prefix, moves[i]],
    ];
  }

  void _load(List<int> prefix) {
    _visited.fillRange(0, _n, 0);
    for (var i = 0; i < prefix.length; i++) {
      _path[i] = prefix[i];
      _visited[prefix[i]] = 1;
    }
  }

  bool _extend(int depth) {
    if (depth == _n) return true;
    final head = _path[depth - 1];
    if (!_feasible(head, _n - depth)) return false;

    final moves = _moves[depth - 1];
    final count = _collectMoves(head, moves);
    for (var i = 0; i < count; i++) {
      final next = moves[i];
      _path[depth] = next;
      _visited[next] = 1;
      if (_extend(depth + 1)) return true;
      _visited[next] = 0;
    }
    return false;
  }

  /// Fills [moves] with the unvisited neighbours of [head], those with the
  /// fewest ways onward first (Warnsdorff's rule). Returns how many.
  int _collectMoves(int head, Int32List moves) {
    var count = 0;
    for (final next in _borders[head]) {
      if (_visited[next] != 0) continue;
      var onward = 0;
      for (final after in _borders[next]) {
        onward += 1 - _visited[after];
      }
      var i = count++;
      for (; i > 0 && _scores[i - 1] > onward; i--) {
        _scores[i] = _scores[i - 1];
        moves[i] = moves[i - 1];
      }
      _scores[i] = onward;
      moves[i] = next;
    }
    return count;
  }

  /// Whether a path from [head] through all [remaining] unvisited regions is
  /// still conceivable. Looks at the graph made of [head] and those regions,
  /// split into its biconnected blocks. A path starting at [head] can exist
  /// only if that graph is connected and the blocks form a single chain with
  /// [head] at one end. This also rejects stranded and multiple dead ends.
  bool _feasible(int head, int remaining) {
    if (remaining == 0) return true;
    _order.fillRange(0, _n, 0);
    _head = head;
    _seen = 0;
    _blocks = 0;
    _leaves = 0;
    _headChildren = 0;
    _explore(head);
    return _seen == remaining + 1 && _headChildren == 1 && _leaves <= 1;
  }

  /// Tarjan's lowpoint search. A "leaf" is a block, away from the head, with
  /// no further blocks hanging from it; a chain has at most one.
  void _explore(int region) {
    final order = ++_seen;
    _order[region] = order;
    var low = order;
    for (final next in _borders[region]) {
      if (_visited[next] != 0 && next != _head) continue;
      if (_order[next] == 0) {
        final blocksBefore = _blocks;
        _explore(next);
        if (region == _head) _headChildren++;
        if (_low[next] >= order && region != _head) {
          if (_blocks == blocksBefore) _leaves++;
          _blocks++;
        }
        if (_low[next] < low) low = _low[next];
      } else if (_order[next] < low) {
        low = _order[next];
      }
    }
    _low[region] = low;
  }
}
