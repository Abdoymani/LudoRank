import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';

/// What put a player above the next one when both have the same points.
enum TieBreaker {
  /// More first places.
  wins,

  /// A better best placement (2nd beats 3rd...).
  bestRank,

  /// Placed above the others more often in the matches they played
  /// together.
  headToHead,
}

class TournamentStanding {
  final String playerId;
  final int points;
  final int matchesPlayed;
  final int wins;
  final int? bestRank;
  final int position;

  /// Set when the next player has the same points: the rule that put this
  /// player above them. Null when the points differ or nothing separates
  /// them (then [tiedWithNext] is true).
  final TieBreaker? aheadBy;

  /// Same points, wins, best placement and head-to-head as the next
  /// player: both share [position].
  final bool tiedWithNext;

  const TournamentStanding({
    required this.playerId,
    required this.points,
    required this.matchesPlayed,
    required this.wins,
    required this.bestRank,
    required this.position,
    this.aheadBy,
    this.tiedWithNext = false,
  });
}

/// Ranks a tournament's players.
///
/// Points first (the total, as decided). Equal points are separated by,
/// in this order: more wins, then the better best placement, then
/// head-to-head among the players still level (how often each one placed
/// above the others in the finished matches they played together).
/// Players level on all of these share the position.
///
/// A match with a computer player gives its points and counts in
/// [TournamentStanding.matchesPlayed], but is left out of every
/// tie-breaker (wins, best placement, head-to-head), as decided on
/// 2026-12-02.
class TournamentStandingsCalculator {
  const TournamentStandingsCalculator();

  List<TournamentStanding> calculate({
    required List<String> participantIds,
    required List<Match> matches,
    required List<MatchPlayer> matchPlayers,
    Map<String, String> playerNames = const {},
  }) {
    final participantSet = participantIds.toSet();

    final points = <String, int>{};
    final matchesPlayed = <String, int>{};
    final wins = <String, int>{};
    final bestRanks = <String, int?>{};

    for (final playerId in participantSet) {
      points[playerId] = 0;
      matchesPlayed[playerId] = 0;
      wins[playerId] = 0;
      bestRanks[playerId] = null;
    }

    // The final's points are not added (its winner is the champion).
    final completedMatchIds = matches
        .where(
          (match) => match.status == MatchStatus.finished && !match.isFinal,
        )
        .map((match) => match.id)
        .toSet();

    // Matches with a computer player: points only, no tie-breakers.
    final botMatchIds = {
      for (final result in matchPlayers)
        if (BotPlayers.isBot(result.playerId)) result.matchId,
    };

    // يمنع احتساب نفس سجل اللاعب مرتين داخل المباراة نفسها.
    final processedEntries = <String>{};

    // Ranks per finished match, for head-to-head.
    final ranksByMatch = <String, Map<String, int>>{};

    for (final result in matchPlayers) {
      if (!completedMatchIds.contains(result.matchId)) continue;
      if (!participantSet.contains(result.playerId)) continue;

      final entryKey = '${result.matchId}:${result.playerId}';
      if (!processedEntries.add(entryKey)) continue;

      points[result.playerId] = points[result.playerId]! + result.points;

      matchesPlayed[result.playerId] = matchesPlayed[result.playerId]! + 1;

      if (botMatchIds.contains(result.matchId)) continue;

      final rank = result.rank;

      if (rank == 1) {
        wins[result.playerId] = wins[result.playerId]! + 1;
      }

      if (rank != null) {
        ranksByMatch.putIfAbsent(result.matchId, () => {})[result.playerId] =
            rank;
        if (bestRanks[result.playerId] == null ||
            rank < bestRanks[result.playerId]!) {
          bestRanks[result.playerId] = rank;
        }
      }
    }

    int compareBest(String a, String b) {
      final bestA = bestRanks[a];
      final bestB = bestRanks[b];
      if (bestA == bestB) return 0;
      if (bestA == null) return 1;
      if (bestB == null) return -1;
      return bestA.compareTo(bestB);
    }

    int compareMain(String a, String b) {
      final byPoints = points[b]!.compareTo(points[a]!);
      if (byPoints != 0) return byPoints;
      final byWins = wins[b]!.compareTo(wins[a]!);
      if (byWins != 0) return byWins;
      return compareBest(a, b);
    }

    int compareNames(String a, String b) {
      final byName = (playerNames[a] ?? a).toLowerCase().compareTo(
        (playerNames[b] ?? b).toLowerCase(),
      );
      return byName != 0 ? byName : a.compareTo(b);
    }

    final sorted = participantSet.toList()
      ..sort((a, b) {
        final main = compareMain(a, b);
        return main != 0 ? main : compareNames(a, b);
      });

    // Head-to-head score inside each group still level after points, wins
    // and best placement.
    final headToHead = <String, int>{};
    var start = 0;
    while (start < sorted.length) {
      var end = start + 1;
      while (end < sorted.length &&
          compareMain(sorted[start], sorted[end]) == 0) {
        end++;
      }
      final group = sorted.sublist(start, end);
      if (group.length > 1) {
        final members = group.toSet();
        for (final id in group) {
          headToHead[id] = 0;
        }
        for (final ranks in ranksByMatch.values) {
          final present = ranks.keys.where(members.contains).toList();
          for (final a in present) {
            for (final b in present) {
              if (a != b && ranks[a]! < ranks[b]!) {
                headToHead[a] = headToHead[a]! + 1;
              }
            }
          }
        }
        group.sort((a, b) {
          final byH2h = headToHead[b]!.compareTo(headToHead[a]!);
          return byH2h != 0 ? byH2h : compareNames(a, b);
        });
        sorted.replaceRange(start, end, group);
      }
      start = end;
    }

    /// The rule that separates [a] from [b] (b right below a), or null.
    TieBreaker? separatedBy(String a, String b) {
      if (wins[a] != wins[b]) return TieBreaker.wins;
      if (compareBest(a, b) != 0) return TieBreaker.bestRank;
      if ((headToHead[a] ?? 0) != (headToHead[b] ?? 0)) {
        return TieBreaker.headToHead;
      }
      return null;
    }

    final standings = <TournamentStanding>[];
    var position = 0;

    for (var i = 0; i < sorted.length; i++) {
      final playerId = sorted[i];
      final previous = i == 0 ? null : sorted[i - 1];
      final next = i + 1 < sorted.length ? sorted[i + 1] : null;

      final sameAsPrevious =
          previous != null &&
          points[previous] == points[playerId] &&
          separatedBy(previous, playerId) == null;
      if (!sameAsPrevious) position = i + 1;

      final levelWithNext = next != null && points[next] == points[playerId];
      final aheadBy = levelWithNext ? separatedBy(playerId, next) : null;

      standings.add(
        TournamentStanding(
          playerId: playerId,
          points: points[playerId]!,
          matchesPlayed: matchesPlayed[playerId]!,
          wins: wins[playerId]!,
          bestRank: bestRanks[playerId],
          position: position,
          aheadBy: aheadBy,
          tiedWithNext: levelWithNext && aheadBy == null,
        ),
      );
    }

    return List.unmodifiable(standings);
  }
}

/// Who won the tournament, the one rule every screen uses.
///
/// The winner of the final when the tournament had one (whatever the
/// standings say). Otherwise, once the tournament is finished, everyone
/// sharing first place who played at least one match. A running
/// tournament without a finished final has no champion yet.
List<String> tournamentChampionIds({
  required bool finished,
  required List<TournamentStanding> standings,
  String? finalWinnerId,
}) {
  if (finalWinnerId != null) return [finalWinnerId];
  if (!finished) return const [];
  return [
    for (final standing in standings)
      if (standing.position == 1 && standing.matchesPlayed > 0)
        standing.playerId,
  ];
}
