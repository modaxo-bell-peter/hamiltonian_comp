/// A minimal test harness, since package:test does not ship with the SDK.
library;

import 'dart:io';

var _passed = 0;
var _failed = 0;

void test(String name, void Function() body) {
  try {
    body();
    _passed++;
  } catch (e, stack) {
    _failed++;
    print('FAIL: $name\n  $e\n$stack');
  }
}

void check(bool condition, [String message = 'check failed']) {
  if (!condition) throw StateError(message);
}

void equals(Object? actual, Object? expected) =>
    check('$actual' == '$expected', 'expected $expected, got $actual');

void report() {
  print('$_passed passed, $_failed failed');
  if (_failed > 0) exitCode = 1;
}
