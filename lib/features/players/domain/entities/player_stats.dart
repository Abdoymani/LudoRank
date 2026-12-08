/// A person's numbers over every finished match (all tournaments).
class PlayerStats {
  /// Their record: matches and wins without matches against the computer.
  final int matches;
  final int wins;

  /// Total points, counted like the standings: computer matches count,
  /// the final does not (the stats sheet's "total points").
  final int points;

  /// Finished matches they played at all, computer ones included.
  final int played;

  const PlayerStats({
    required this.matches,
    required this.wins,
    required this.points,
    this.played = 0,
  });

  static const PlayerStats empty = PlayerStats(matches: 0, wins: 0, points: 0);
}
