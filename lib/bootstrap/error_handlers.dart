import 'package:flutter/foundation.dart';

import 'package:ludo_rank/features/error_log/domain/error_log.dart';

/// Sends every uncaught error to [log] as well, then to the handler that
/// was there before (so errors still print in debug, and the test
/// framework still sees them).
///
/// - Errors in Flutter (build, layout, gestures): [FlutterError.onError].
/// - Everything else, async errors included:
///   [PlatformDispatcher.onError].
void installErrorLogHandlers(ErrorLog log, {PlatformDispatcher? dispatcher}) {
  final previousFlutter = FlutterError.onError;
  FlutterError.onError = (details) {
    log.record(details.exception, details.stack, source: 'flutter');
    (previousFlutter ?? FlutterError.presentError)(details);
  };

  final platform = dispatcher ?? PlatformDispatcher.instance;
  final previousPlatform = platform.onError;
  platform.onError = (error, stack) {
    log.record(error, stack, source: 'platform');
    // false: not handled here, so the engine prints it as before.
    return previousPlatform?.call(error, stack) ?? false;
  };
}
