/// The computer players: real rows in the players table (match_players
/// needs one), with reserved ids. They never show in the players list,
/// never join a tournament and never appear in standings, honours or
/// stats: they only fill seats in a match.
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

  static const List<int> numbers = [1, 2, 3];
}
