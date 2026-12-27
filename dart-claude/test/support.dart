/// A very small test harness (package:test does not ship with the SDK) and
/// helpers shared by the tests.
library;

import 'dart:async';
import 'dart:convert';

import '../lib/loader.dart';

final _tests = <(String, FutureOr<void> Function())>[];

void test(String name, FutureOr<void> Function() body) =>
    _tests.add((name, body));

/// Runs everything registered and returns the number of failures.
Future<int> runTests() async {
  var failures = 0;
  for (final (name, body) in _tests) {
    try {
      await Future.sync(body).timeout(const Duration(seconds: 60));
      print('ok    $name');
    } catch (e, stack) {
      failures++;
      print('FAIL  $name\n      $e\n$stack');
    }
  }
  print('${_tests.length - failures} passed, $failures failed');
  return failures;
}

void check(bool condition, [String message = 'check failed']) {
  if (!condition) throw StateError(message);
}

void checkEquals(Object? actual, Object? expected) =>
    check('$actual' == '$expected', 'expected $expected, got $actual');

void checkThrows<T>(void Function() body, String fragment) {
  try {
    body();
  } catch (e) {
    check(e is T && '$e'.contains(fragment), 'wrong error: $e');
    return;
  }
  throw StateError('expected an error containing "$fragment"');
}

/// Map file text for a graph given as edges such as `a-b`, plus lone regions.
String mapJson(List<String> edges, [List<String> lone = const []]) {
  final borders = <String, List<String>>{for (final code in lone) code: []};
  for (final edge in edges) {
    final [a, b] = edge.split('-');
    borders.putIfAbsent(a, () => []).add(b);
    borders.putIfAbsent(b, () => []).add(a);
  }
  return jsonEncode({
    'states': {
      for (final MapEntry(:key, :value) in borders.entries)
        key: {'name': key.toUpperCase(), 'borders': value},
    },
  });
}

/// Fails unless [route] satisfies all four conditions of the task.
void checkRoute(RegionMap map, int start, List<int>? route) {
  check(route != null, 'no route found from ${map.codes[start]}');
  check(route!.first == start, 'starts in the wrong place');
  check(route.length == map.length, 'visits ${route.length} of ${map.length}');
  check(route.toSet().length == map.length, 'visits a region twice');
  for (var i = 1; i < route.length; i++) {
    check(
      map.borders[route[i - 1]].contains(route[i]),
      '${map.codes[route[i - 1]]} and ${map.codes[route[i]]} do not border',
    );
  }
}
