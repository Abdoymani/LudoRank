/// An error whose message is written for the user (Arabic, no technical
/// detail), so screens can show it as it is.
///
/// It is a [StateError], so code that catches StateError keeps working.
/// Pure Dart, so the domain layer can throw it.
class UserFacingError extends StateError {
  UserFacingError(super.message);
}
