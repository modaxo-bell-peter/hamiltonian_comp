/// Run from the project directory: dart run test/all_test.dart
library;

import 'dart:io';

import 'cli_test.dart';
import 'finder_test.dart';
import 'loader_test.dart';
import 'support.dart';

Future<void> main() async {
  loaderTests();
  finderTests();
  cliTests();
  exit(await runTests() == 0 ? 0 : 1);
}
