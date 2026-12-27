/// Command-line handling, timing and output.
library;

import 'dart:io';

import 'loader.dart';
import 'parallel.dart';

const usage = '''
usage: run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--file PATH]
  --threads N     use up to N cores (default 1)
  --start CODE    region to start from (default wdc)
  --regions LIST  visit only these regions; must include the start
  --file PATH     map to read (default states.json)''';

const runs = 10;

class Options {
  int threads = 1;
  String start = 'wdc';
  List<String>? regions;
  String file = 'states.json';
}

/// Throws [FormatException] on bad arguments. A repeated option takes its last
/// value, which lets run.sh supply a default that the caller can override.
Options parseOptions(List<String> args) {
  final options = Options();
  for (var i = 0; i < args.length; i += 2) {
    final name = args[i];
    if (!const {'--threads', '--start', '--regions', '--file'}.contains(name)) {
      throw FormatException('unknown argument "$name"');
    }
    if (i + 1 == args.length) throw FormatException('$name needs a value');
    final value = args[i + 1];
    switch (name) {
      case '--threads':
        final threads = int.tryParse(value);
        if (threads == null || threads < 1) {
          throw FormatException('--threads needs a positive whole number');
        }
        options.threads = threads;
      case '--start':
        options.start = value;
      case '--regions':
        options.regions = [for (final c in value.split(',')) c.trim()];
      case '--file':
        options.file = value;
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

/// Runs the program and returns its exit status.
Future<int> run(List<String> args, StringSink out, StringSink err) async {
  final RegionMap map;
  final int start;
  final int threads;
  try {
    final options = parseOptions(args);
    var loaded = loadMap(options.file);
    if (options.regions case final regions?) {
      loaded = loaded.restrictedTo(regions);
    }
    map = loaded;
    start = map.indexOf(options.start);
    // Workers beyond the number of cores would only get in each other's way.
    threads = options.threads.clamp(1, Platform.numberOfProcessors);
  } on FormatException catch (e) {
    err.writeln('error: ${e.message}\n$usage');
    return 2;
  } on MapException catch (e) {
    err.writeln('error: $e');
    return 1;
  }

  List<int>? route;
  final times = <double>[];
  for (var i = 0; i < runs; i++) {
    final watch = Stopwatch()..start();
    final found = await findRoute(map, start, threads);
    watch.stop();
    times.add(watch.elapsedMicroseconds / 1000);
    if (i == 0) route = found;
  }

  out.writeln(
    route == null
        ? 'No route exists'
        : [for (final region in route) map.codes[region]].join('->'),
  );
  out.writeln('Median time: ${median(times).toStringAsFixed(2)} ms');
  return 0;
}
