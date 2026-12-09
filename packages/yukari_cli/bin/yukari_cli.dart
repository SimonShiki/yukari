import 'dart:io';

import 'package:yukari_cli/src/cli/runner.dart';

Future<void> main(List<String> args) async {
  exitCode = await runYukariCli(args);
}
