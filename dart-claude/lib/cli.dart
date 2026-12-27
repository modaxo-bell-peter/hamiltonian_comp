/// Command line handling, output and timing.
library;

import 'finder.dart';
import 'loader.dart';

const usage = '''
usage: run.sh [--data FILE] [--start CODE] [--regions CODE,CODE,...]

  --data FILE      map to read (default: states.json beside run.sh)
  --start CODE     region the route starts in (default: wdc)
  --regions LIST   visit only these regions (default: all in the map)
  --help           show this message''';

const timedRuns = 10;

class Options {
  String data = 'states.json';
  String start = 'wdc';
  List<String>? regions;
  bool help = false;
}

/// Parses `--name value` and `--name=value`. A repeated option replaces the
/// earlier one. Throws [FormatException] on anything else.
Options parseOptions(List<String> args) {
  final options = Options();
  for (var i = 0; i < args.length; i++) {
    final equals = args[i].indexOf('=');
    final name = equals < 0 ? args[i] : args[i].substring(0, equals);
    if (name == '--help' && equals < 0) {
      options.help = true;
      continue;
    }
    if (!const {'--data', '--start', '--regions'}.contains(name)) {
      throw FormatException('unknown argument "${args[i]}"');
    }
    final String value;
    if (equals >= 0) {
      value = args[i].substring(equals + 1);
    } else if (i + 1 < args.length) {
      value = args[++i];
    } else {
      throw FormatException('$name needs a value');
    }
    switch (name) {
      case '--data':
        options.data = value;
      case '--start':
        options.start = value;
      case '--regions':
        options.regions = [
          for (final code in value.split(','))
            if (code.trim().isNotEmpty) code.trim(),
        ];
    }
  }
  return options;
}

double median(List<double> values) {
  final sorted = [...values]..sort();
  final middle = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[middle]
      : (sorted[middle - 1] + sorted[middle]) / 2;
}

/// Runs the program, writing lines to [out] and [err]; returns the exit code.
int runCli(List<String> args, StringSink out, StringSink err) {
  try {
    final options = parseOptions(args);
    if (options.help) {
      out.writeln(usage);
      return 0;
    }
    var map = loadMap(options.data);
    final wanted = options.regions;
    if (wanted != null) map = map.restrictedTo(wanted);
    final start = map.indexOf(options.start);
    if (map.codes.length > maxRegions) {
      throw MapError('at most $maxRegions regions can be searched, '
          'got ${map.codes.length}');
    }

    // Only the search is timed; each run starts with no remembered state.
    List<int>? route;
    final times = <double>[];
    final watch = Stopwatch()..start();
    for (var run = 0; run < timedRuns; run++) {
      watch.reset();
      route = findRoute(map.neighbours, start);
      times.add(watch.elapsedTicks * 1000 / watch.frequency);
    }

    out.writeln(route == null
        ? 'No route exists'
        : route.map((i) => map.codes[i]).join('->'));
    out.writeln('Median time: ${median(times).toStringAsFixed(2)} ms');
    return 0;
  } on FormatException catch (e) {
    err.writeln('error: ${e.message}\n$usage');
    return 2;
  } on MapError catch (e) {
    err.writeln('error: ${e.message}');
    return 1;
  }
}
