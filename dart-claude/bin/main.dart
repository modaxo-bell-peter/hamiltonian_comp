import 'dart:io';

import '../lib/cli.dart';

void main(List<String> args) {
  exitCode = runCli(args, stdout, stderr);
}
