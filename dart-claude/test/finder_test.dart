import 'dart:math';

import '../lib/finder.dart';
import '../lib/loader.dart';
import 'support.dart';

List<Set<int>> graph(int n, Iterable<(int, int)> edges) {
  final result = List.generate(n, (_) => <int>{});
  for (final (a, b) in edges) {
    result[a].add(b);
    result[b].add(a);
  }
  return result;
}

void checkRoute(List<Set<int>> g, int start, List<int>? route) {
  check(route != null, 'no route found');
  equals(route!.first, start);
  equals(route.length, g.length);
  equals(route.toSet().length, g.length);
  for (var i = 1; i < route.length; i++) {
    check(g[route[i - 1]].contains(route[i]), 'step $i crosses no border');
  }
}

/// Unpruned search, as an independent oracle for small graphs.
bool bruteForce(List<Set<int>> g, int at, Set<int> visited) =>
    visited.length == g.length ||
    g[at].any((next) =>
        !visited.contains(next) && bruteForce(g, next, {...visited, next}));

List<(int, int)> path(int n) => [for (var i = 1; i < n; i++) (i - 1, i)];

void finderTests() {
  final usa = loadMap('states.json');

  test('tour from the District of Columbia', () {
    final start = usa.indexOf('wdc');
    checkRoute(usa.neighbours, start, findRoute(usa.neighbours, start));
  });

  // Maine borders one region, so a route must start or end there. Every other
  // start is checked for validity whenever it has a route at all.
  test('every start region gives a valid route or none', () {
    var routes = 0;
    for (var start = 0; start < usa.codes.length; start++) {
      final route = findRoute(usa.neighbours, start);
      if (route == null) continue;
      routes++;
      checkRoute(usa.neighbours, start, route);
    }
    check(routes > 1, 'only $routes starts have routes');
  });

  test('subset of regions', () {
    final map = usa.restrictedTo(
        ['wdc', 'md', 'va', 'de', 'pa', 'nj', 'ny', 'ct', 'ma', 'vt', 'nh', 'me']);
    final start = map.indexOf('wdc');
    checkRoute(map.neighbours, start, findRoute(map.neighbours, start));
  });

  test('disconnected subset has no route', () {
    final map = usa.restrictedTo(['wdc', 'md', 'ca']);
    equals(findRoute(map.neighbours, map.indexOf('wdc')), null);
  });

  test('single region', () => equals(findRoute(graph(1, []), 0), [0]));

  test('two dead ends away from the start', () {
    equals(findRoute(graph(4, [(0, 1), (1, 2), (1, 3)]), 0), null);
  });

  test('start in the middle of a path', () {
    equals(findRoute(graph(3, path(3)), 1), null);
  });

  test('largest supported size uses all 64 bits', () {
    final g = graph(64, path(64));
    checkRoute(g, 0, findRoute(g, 0));
    checkRoute(g, 63, findRoute(g, 63));
  });

  test('too many regions, or a bad start, are errors', () {
    for (final (g, start) in [(graph(65, path(65)), 0), (graph(2, []), 2)]) {
      var threw = false;
      try {
        findRoute(g, start);
      } on ArgumentError {
        threw = true;
      }
      check(threw);
    }
  });

  test('agrees with brute force on random graphs', () {
    final random = Random(1);
    var solvable = 0;
    const trials = 4000;
    for (var trial = 0; trial < trials; trial++) {
      final n = 1 + random.nextInt(10);
      final density = 0.1 + random.nextDouble() * 0.6;
      final g = graph(n, [
        for (var a = 0; a < n; a++)
          for (var b = a + 1; b < n; b++)
            if (random.nextDouble() < density) (a, b),
      ]);
      final start = random.nextInt(n);
      final route = findRoute(g, start);
      final expected = bruteForce(g, start, {start});
      check((route != null) == expected, 'trial $trial: $g from $start');
      if (route != null) {
        solvable++;
        checkRoute(g, start, route);
      }
    }
    check(solvable > trials ~/ 10 && solvable < trials * 9 ~/ 10);
  });

  test('every start and many subsets of the map finish quickly', () {
    final watch = Stopwatch()..start();
    final random = Random(2);
    for (var trial = 0; trial < 500; trial++) {
      final map = usa.restrictedTo(
          usa.codes.where((_) => random.nextDouble() < 0.85).toList());
      final start = random.nextInt(map.codes.length);
      final route = findRoute(map.neighbours, start);
      if (route != null) checkRoute(map.neighbours, start, route);
    }
    check(watch.elapsed.inSeconds < 30, 'took ${watch.elapsed}');
  });
}
