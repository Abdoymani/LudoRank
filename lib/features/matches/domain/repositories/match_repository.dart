import '../entities/match.dart';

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
}
