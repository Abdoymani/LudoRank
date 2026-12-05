/// The computer players' rows in the players table (see `BotPlayers`).
abstract interface class BotPlayerRepository {
  /// Makes sure computer players 1..[count] exist, creating their rows the
  /// first time a match needs them.
  Future<void> ensure(int count);
}
