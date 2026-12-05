/// A finished tournament and who won it.
class TournamentTitle {
  final String tournamentId;
  final String tournamentName;

  /// Usually one player; several only when they are level on everything.
  /// The final's winner when the tournament had one.
  final List<String> championIds;

  /// Set when the champion won the tournament's final.
  final String? finalWinnerId;

  const TournamentTitle({
    required this.tournamentId,
    required this.tournamentName,
    required this.championIds,
    this.finalWinnerId,
  });
}

/// One line on the honours board.
class HonourEntry {
  final String playerId;
  final String name;

  /// The number the line is ranked by (titles, percent, captures, wins in
  /// a row).
  final int value;

  /// More context, such as "8 من 12".
  final String? detail;

  const HonourEntry({
    required this.playerId,
    required this.name,
    required this.value,
    this.detail,
  });
}

/// The best players over every tournament.
class HonoursBoard {
  final List<HonourEntry> mostTitles;
  final List<HonourEntry> bestWinRate;
  final List<HonourEntry> mostCaptures;
  final List<HonourEntry> longestStreak;

  const HonoursBoard({
    required this.mostTitles,
    required this.bestWinRate,
    required this.mostCaptures,
    required this.longestStreak,
  });

  bool get isEmpty =>
      mostTitles.isEmpty &&
      bestWinRate.isEmpty &&
      mostCaptures.isEmpty &&
      longestStreak.isEmpty;
}

/// Current and longest run of wins, from first places in time order.
class WinStreak {
  final int current;
  final int best;

  const WinStreak({required this.current, required this.best});

  static WinStreak of(Iterable<bool> wonInOrder) {
    var current = 0;
    var best = 0;
    for (final won in wonInOrder) {
      current = won ? current + 1 : 0;
      if (current > best) best = current;
    }
    return WinStreak(current: current, best: best);
  }
}

/// Reads tournament winners and the all-time honours board from the
/// database. Only finished matches count; computer players never appear.
abstract interface class HonoursService {
  /// Win rate needs at least this many finished matches.
  static const int minMatchesForWinRate = 5;

  /// How many lines each list of the board keeps.
  static const int boardSize = 3;

  /// Every finished tournament with its champion(s), newest first.
  ///
  /// The champion is the winner of the tournament's final when it had
  /// one, else the top of the standings (total points, then the
  /// tie-breakers), exactly what the tournament page shows.
  Future<List<TournamentTitle>> titles();

  /// [playerId]'s run of wins (all tournaments, or one).
  Future<WinStreak> streakOf(String playerId, {String? tournamentId});

  Future<HonoursBoard> board();
}
