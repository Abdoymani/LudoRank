import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:ludo_rank/core/database/database_checkpointer.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/error_log/domain/error_log.dart';

// Kept for the whole app lifetime.
AppLifecycleListener? _lifecycleListener;

Future<void> initialize({ErrorLog? errorLog}) async {
  // Initialize application dependencies (settings, database, services).
  await initDependencies(errorLog: errorLog);

  // Drop error log entries that are too old (never throws).
  unawaited(sl<ErrorLog>().prune());

  // Going to the background: fold the WAL into the database file so an
  // Android Auto Backup taken now is consistent.
  _lifecycleListener ??= AppLifecycleListener(
    onPause: () => sl<DatabaseCheckpointer>().checkpoint(),
  );
}
