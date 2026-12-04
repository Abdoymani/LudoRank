import 'package:flutter/foundation.dart';

import 'package:ludo_rank/core/errors/user_facing_error.dart';

export 'package:ludo_rank/core/errors/user_facing_error.dart';

/// The text to show for [error]: its own message when it was written for
/// the user, otherwise [fallback]. The technical error only goes to the
/// log, never to the screen.
String userMessage(Object error, String fallback) {
  if (error is UserFacingError) return error.message;
  debugPrint('$fallback ($error)');
  return fallback;
}
