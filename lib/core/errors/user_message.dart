import 'package:flutter/foundation.dart';

/// An error whose message is written for the user (Arabic, no technical
/// detail), so screens can show it as it is.
///
/// It is a [StateError], so code that catches StateError keeps working.
class UserFacingError extends StateError {
  UserFacingError(super.message);
}

/// The text to show for [error]: its own message when it was written for
/// the user, otherwise [fallback]. The technical error only goes to the
/// log, never to the screen.
String userMessage(Object error, String fallback) {
  if (error is UserFacingError) return error.message;
  debugPrint('$fallback ($error)');
  return fallback;
}
