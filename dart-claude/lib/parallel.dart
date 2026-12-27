/// Spreads the search over several isolates, each able to run on its own core.
library;

import 'dart:async';
import 'dart:isolate';

import 'finder.dart';
import 'loader.dart';

/// Subtrees per worker. Their sizes vary wildly, so workers take them one at a
/// time from a shared queue.
const _tasksPerWorker = 16;

/// Finds a route from [start], or null if none exists. With [threads] of 1 the
/// search runs on the calling isolate and nothing is spawned.
Future<List<int>?> findRoute(RegionMap map, int start, int threads) async {
  final finder = Finder(map);
  if (threads <= 1 || map.length == 1) return finder.solve([start]);

  // Grow the search tree level by level until there is enough to share out.
  var tasks = [
    [start],
  ];
  while (tasks.isNotEmpty && tasks.length < threads * _tasksPerWorker) {
    if (tasks.first.length == map.length) return tasks.first;
    tasks = [for (final task in tasks) ...finder.branches(task)];
  }
  if (tasks.isEmpty) return null;
  return _search(map, tasks, threads);
}

/// Runs [tasks] on up to [threads] workers. The first route found wins.
Future<List<int>?> _search(
  RegionMap map,
  List<List<int>> tasks,
  int threads,
) async {
  final inbox = ReceivePort();
  final exits = ReceivePort();
  final workers = <Isolate>[];
  final count = threads < tasks.length ? threads : tasks.length;
  List<int>? route;
  try {
    for (var i = 0; i < count; i++) {
      workers.add(
        await Isolate.spawn(
          _work,
          (inbox.sendPort, map),
          onError: inbox.sendPort,
          onExit: exits.sendPort,
        ),
      );
    }
    var next = 0;
    var idle = 0;
    await for (final message in inbox) {
      // A worker sends (its port, result of its last task).
      if (message case (final SendPort worker, final List<int>? result)) {
        if (result != null) {
          route = result;
          break;
        }
        if (next < tasks.length) {
          worker.send(tasks[next++]);
        } else if (++idle == count) {
          break;
        }
      } else {
        throw StateError('search worker failed: $message');
      }
    }
  } finally {
    // Stop the others, and wait so that none outlives this call.
    for (final worker in workers) {
      worker.kill(priority: Isolate.immediate);
    }
    if (workers.isNotEmpty) await exits.take(workers.length).drain<void>();
    exits.close();
    inbox.close();
  }
  return route;
}

void _work((SendPort, RegionMap) setup) {
  final (main, map) = setup;
  final finder = Finder(map);
  final tasks = ReceivePort();
  main.send((tasks.sendPort, null));
  tasks.listen((task) {
    main.send((tasks.sendPort, finder.solve(task as List<int>)));
  });
}
