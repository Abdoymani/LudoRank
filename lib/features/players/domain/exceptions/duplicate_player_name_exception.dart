/// Thrown when a player name is already used by another player once both
/// are normalised (see normalizePlayerName).
class DuplicatePlayerNameException implements Exception {
  const DuplicatePlayerNameException();

  /// Shown to the user.
  String get message =>
      'فيه لاعب بنفس الاسم خلاص. '
      'الأسماء اللي بتختلف في الهمزة أو التشكيل أو المسافات أو حالة الحروف '
      'بتتحسب نفس الاسم، اختار اسم تاني.';

  @override
  String toString() => 'DuplicatePlayerNameException: $message';
}
