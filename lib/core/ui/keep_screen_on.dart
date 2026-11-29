import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen awake (or lets it sleep again). Tests replace it,
/// because there is no wakelock plugin in widget tests.
@visibleForTesting
Future<void> Function(bool on) setKeepScreenOnImpl = (on) =>
    WakelockPlus.toggle(enable: on);

/// Keeps the screen on while a match is open. Never throws: a phone that
/// refuses only means the screen may turn off as usual.
Future<void> keepScreenOn(bool on) async {
  try {
    await setKeepScreenOnImpl(on);
  } catch (e) {
    debugPrint('Keep screen on ($on) failed: $e');
  }
}
