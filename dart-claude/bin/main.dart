import 'dart:io';

import '../lib/cli.dart';

Future<void> main(List<String> args) async {
  exitCode = await run(args, stdout, stderr);
}
