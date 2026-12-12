import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ludo_rank/bootstrap/bootstrap.dart';
import 'package:ludo_rank/bootstrap/error_handlers.dart';
import 'package:ludo_rank/features/error_log/data/file_error_log.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // First, so errors while starting are kept too.
  final errorLog = FileErrorLog(directory: getApplicationSupportDirectory);
  installErrorLogHandlers(errorLog);

  await bootstrap(errorLog: errorLog);
}
