import 'dart:io';

import '../lib/cli.dart';
import 'support.dart';

/// Runs `run.sh`, returning the exit code and the lines of each stream.
(int, List<String>, String) run(List<String> args, {String? from}) {
  final script = File('run.sh').absolute.path;
  final result = Process.runSync(script, args, workingDirectory: from);
  final out = '${result.stdout}'.trimRight();
  return (result.exitCode, out.split('\n'), '${result.stderr}');
}

final timing = RegExp(r'^Median time: \d+\.\d\d ms$');

void cliTests() {
  test('median', () {
    equals(median([3, 1, 2]), 2.0);
    equals(median([4, 1, 3, 2]), 2.5);
  });

  test('default run prints a full route then the time', () {
    final (code, out, err) = run([]);
    check(code == 0, err);
    equals(out.length, 2);
    check(out[0].startsWith('wdc->'));
    equals(out[0].split('->').toSet().length, 49);
    check(timing.hasMatch(out[1]), out[1]);
  });

  test('different start and regions', () {
    final (code, out, _) = run(['--start=pa', '--regions', 'wdc,md,pa']);
    equals(code, 0);
    equals(out[0], 'pa->md->wdc');
  });

  test('no route', () {
    final (code, out, _) = run(['--regions', 'wdc,ca']);
    equals(code, 0);
    equals(out[0], 'No route exists');
    check(timing.hasMatch(out.last));
  });

  test('map comes from the file, relative to the caller', () {
    final temp = Directory.systemTemp.createTempSync('tour');
    try {
      File('${temp.path}/map.json').writeAsStringSync('{"states": {'
          '"x": {"name": "X", "borders": ["y"]},'
          '"y": {"name": "Y", "borders": ["x"]}}}');
      final (code, out, err) =
          run(['--data', 'map.json', '--start', 'y'], from: temp.path);
      check(code == 0, err);
      equals(out[0], 'y->x');
    } finally {
      temp.deleteSync(recursive: true);
    }
  });

  test('errors are reported with a non-zero exit code', () {
    const cases = {
      '--start xx': (1, 'unknown region'),
      '--regions md,va': (1, 'unknown region "wdc"'),
      '--data nope.json': (1, 'cannot read'),
      '--start': (2, 'needs a value'),
      '--bogus': (2, 'unknown argument'),
    };
    cases.forEach((args, expected) {
      final (code, _, err) = run(args.split(' '));
      equals(code, expected.$1);
      check(err.contains(expected.$2), err);
    });
  });
}
