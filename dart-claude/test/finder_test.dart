import 'dart:math';

import '../lib/loader.dart';
import '../lib/parallel.dart';
import 'support.dart';

/// Exhaustive search with no pruning: slow, but obviously right.
bool bruteForce(RegionMap map, int region, Set<int> seen) {
  if (seen.length == map.length) return true;
  for (final next in map.borders[region]) {
    if (seen.add(next)) {
      final found = bruteForce(map, next, seen);
      seen.remove(next);
      if (found) return true;
    }
  }
  return false;
}

RegionMap gridMap(int width, int height) => parseMap(
  mapJson([
    for (var y = 0; y < height; y++)
      for (var x = 0; x < width; x++) ...[
        if (x + 1 < width) '${x}_$y-${x + 1}_$y',
        if (y + 1 < height) '${x}_$y-${x}_${y + 1}',
      ],
  ]),
);

void finderTests() {
  for (final threads in [1, 4]) {
    test('solves the task from wdc ($threads threads)', () async {
      final map = loadMap('states.json');
      final start = map.indexOf('wdc');
      checkRoute(map, start, await findRoute(map, start, threads));
    });

    test('handles every start region ($threads threads)', () async {
      final map = loadMap('states.json');
      final maine = map.indexOf('me');
      var solved = 0;
      for (var start = 0; start < map.length; start++) {
        final route = await findRoute(map, start, threads);
        if (route == null) continue;
        solved++;
        checkRoute(map, start, route);
        // Maine has one neighbour, so it must be at one end.
        check(route.first == maine || route.last == maine);
      }
      check(solved > 0);
      // New Hampshire is Maine's only way out: starting there strands one side.
      checkEquals(await findRoute(map, map.indexOf('nh'), threads), null);
    });

    test('reports impossible maps ($threads threads)', () async {
      for (final text in [
        mapJson(['a-b'], ['c']), // disconnected
        mapJson(['a-b', 'b-c', 'b-d']), // two dead ends
        // The start in the middle of a line.
        mapJson(['b-a', 'a-c']),
      ]) {
        final map = parseMap(text);
        checkEquals(await findRoute(map, map.indexOf('a'), threads), null);
      }
    });

    test('solves a map of more than 64 regions ($threads threads)', () async {
      final map = gridMap(10, 10);
      checkRoute(map, 0, await findRoute(map, 0, threads));
    });

    test('agrees with brute force on random maps ($threads threads)', () async {
      final random = Random(1);
      var yes = 0, no = 0;
      for (var trial = 0; trial < (threads == 1 ? 3000 : 300); trial++) {
        final n = 1 + random.nextInt(9);
        final density = 0.15 + random.nextDouble() * 0.6;
        final map = parseMap(
          mapJson(
            [
              for (var i = 0; i < n; i++)
                for (var j = i + 1; j < n; j++)
                  if (random.nextDouble() < density) 'r$i-r$j',
            ],
            [for (var i = 0; i < n; i++) 'r$i'],
          ),
        );
        final start = random.nextInt(n);
        final route = await findRoute(map, start, threads);
        if (bruteForce(map, start, {start})) {
          checkRoute(map, start, route);
          yes++;
        } else {
          checkEquals(route, null);
          no++;
        }
      }
      check(yes > 50 && no > 50, 'unbalanced sample: $yes yes, $no no');
    });
  }

  test('a single region is its own route', () async {
    final map = loadMap('states.json').restrictedTo(['wdc']);
    checkEquals(await findRoute(map, 0, 4), [0]);
  });

  test('handles a subset of the regions', () async {
    final map = loadMap(
      'states.json',
    ).restrictedTo(['me', 'nh', 'vt', 'ma', 'ri', 'ct', 'ny']);
    final start = map.indexOf('ny');
    checkRoute(map, start, await findRoute(map, start, 1));
  });
}
