#!/usr/bin/env bash
# Static analysis followed by the tests.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
dart pub get --offline
dart analyze --fatal-infos
dart run --enable-asserts test/all_test.dart
