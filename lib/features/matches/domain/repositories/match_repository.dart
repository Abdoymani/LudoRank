import '../entities/match.dart';

/// A cancelled match that lost players: they were deleted after it was
/// cancelled (decision 08, 2026-12-06).
class CancelledMatchRoster {
  /// How many players it was made with.
  final int original;

  /// How many of them still exist.
  final int present;

  const CancelledMatchRoster({required this.original, required this.present});

  int get deleted => original - present;

  @override
  bool operator ==(Object other) =>
      other is CancelledMatchRoster &&
      other.original == original &&
      other.present == present;

  @override
  int get hashCode => Object.hash(original, present);

  @override
  String toString() => 'CancelledMatchRoster($present of $original)';
}

abstract interface class MatchRepository {
  /// جميع مباريات بطولة معينة
  Future<List<Match>> getTournamentMatches(String tournamentId);
  Future<List<Match>> getAllMatches();

  /// مباراة واحدة
  Future<Match?> getById(String id);

  /// إنشاء مباراة جديدة
  Future<void> create(Match match);

  /// تحديث المباراة
  Future<void> update(Match match);

  /// The cancelled matches of [tournamentId] that lost players, by match id.
  Future<Map<String, CancelledMatchRoster>> deletedPlayers(String tournamentId);
}
