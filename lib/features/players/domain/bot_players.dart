/// The computer players: real rows in the players table (match_players
/// needs one), with reserved ids. They never show in the players list,
/// never join a tournament and never appear in standings, honours or
/// stats: they only fill seats in a match. A match against them gives
/// tournament points but is left out of the players' own records.
class BotPlayers {
  const BotPlayers._();

  static const String idPrefix = 'bot-';

  /// At most this many computer players in one match (one seat stays
  /// for a person).
  static const int maxPerMatch = 3;

  static bool isBot(String playerId) => playerId.startsWith(idPrefix);

  /// The id of computer player [number] (1..[maxPerMatch]).
  static String idOf(int number) => '$idPrefix$number';

  /// The name shown on the board and in results.
  static String nameOf(int number) => 'الكمبيوتر $number';

  /// 1..[maxPerMatch], the computer players a match can have.
  static final List<int> numbers = List.unmodifiable([
    for (var n = 1; n <= maxPerMatch; n++) n,
  ]);

  /// SQL condition, for a query where `m` is the matches table: the match
  /// has no computer player. Matches against the computer count only for
  /// tournament points, never for a player's own record (matches, wins,
  /// win rate, head-to-head, streaks, honours).
  static const String noBotInMatchSql =
      'NOT EXISTS (SELECT 1 FROM match_players bp '
      "WHERE bp.match_id = m.id AND bp.player_id LIKE '$idPrefix%')";

  /// SQL condition, for a query where `m` is the matches table: a match
  /// that counts for a player's own record (finished, no computer player).
  static const String recordMatchSql =
      "m.status = 'finished' AND $noBotInMatchSql";
}
