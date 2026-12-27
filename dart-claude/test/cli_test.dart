import '../lib/cli.dart';
import 'support.dart';

/// Runs the program in process, returning (status, stdout lines, stderr).
Future<(int, List<String>, String)> invoke(List<String> args) async {
  final out = StringBuffer(), err = StringBuffer();
  final status = await run(args, out, err);
  return (status, out.toString().trimRight().split('\n'), err.toString());
}

final timeLine = RegExp(r'^Median time: \d+\.\d\d ms$');

void cliTests() {
  test('prints the route and then the median time', () async {
    for (final threads in ['1', '4', '100000']) {
      final (status, lines, _) = await invoke(['--threads', threads]);
      checkEquals(status, 0);
      checkEquals(lines.length, 2);
      check(lines[0].startsWith('wdc->'));
      checkEquals(lines[0].split('->').toSet().length, 49);
      check(timeLine.hasMatch(lines[1]), lines[1]);
    }
  });

  test('prints "No route exists"', () async {
    final (status, lines, _) = await invoke(['--start', 'nh']);
    checkEquals(status, 0);
    checkEquals(lines.first, 'No route exists');
    check(timeLine.hasMatch(lines.last));
  });

  test('accepts a start and a list of regions', () async {
    final (status, lines, _) = await invoke([
      '--start',
      'me',
      '--regions',
      'vt,nh,me',
    ]);
    checkEquals(status, 0);
    checkEquals(lines.first, 'me->nh->vt');
  });

  test('rejects bad arguments and unknown regions', () async {
    for (final args in [
      ['--threads', '0'],
      ['--threads', 'two'],
      ['--threads'],
      ['--bogus', '1'],
      ['--start', 'xx'],
      ['--regions', 'md,va'], // leaves out the start
      ['--file', 'missing.json'],
    ]) {
      final (status, _, error) = await invoke(args);
      check(status != 0 && error.startsWith('error: '), '$args: $error');
    }
  });

  test('takes the median of an even number of times', () {
    checkEquals(median([4, 1, 3, 2]), 2.5);
  });
}
