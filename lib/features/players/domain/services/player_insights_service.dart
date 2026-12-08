import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/features/tournaments/domain/services/honours_service.dart';

/// Wins over matches in one game mode.
class ModeRecord {
  final GameMode mode;
  final int matches;
  final int wins;

  const ModeRecord({
    required this.mode,
    required this.matches,
    required this.wins,
  });

  /// Whole percent, 0 when no matches.
  int get winRate => matches == 0 ? 0 : (wins * 100 / matches).round();
}

/// How a player did against one opponent in the matches they played
/// together: who finished higher.
class HeadToHeadRecord {
  final String opponentId;
  final int matches;
  final int ahead;
  final int behind;

  const HeadToHeadRecord({
    required this.opponentId,
    required this.matches,
    required this.ahead,
    required this.behind,
  });
}

/// A tournament a player has finished matches in.
class PlayedTournament {
  final String id;
  final String name;

  const PlayedTournament({required this.id, required this.name});
}

/// The last match a player finished (the newest record match).
class LastMatchSummary {
  final String tournamentName;

  /// The player's place in it (1 = won), null when it was not stored.
  final int? rank;

  /// How many players the match had.
  final int playersCount;
  final int points;

  const LastMatchSummary({
    required this.tournamentName,
    required this.rank,
    required this.playersCount,
    required this.points,
  });
}

/// A player's deeper numbers over every finished match (or one
/// tournament's, see [PlayerInsightsService.load]).
class PlayerInsights {
  final int matches;
  final int wins;

  /// Finished matches that kept counts (played after the match log was
  /// added). The counts below cover only these.
  final int matchesWithCounts;
  final int captures;
  final int timesCaptured;
  final int sixes;
  final int rolls;

  final List<ModeRecord> modes;
  final List<HeadToHeadRecord> opponents;

  /// Names of the tournaments this player won, newest first.
  final List<String> titles;

  final WinStreak streak;

  /// Every tournament the player has finished matches in (for the filter;
  /// always all of them, even when the numbers cover one).
  final List<PlayedTournament> tournaments;

  /// How many times the player finished 1st, 2nd, 3rd and 4th, by place.
  /// A place that never happened is left out ([placementCount] reads 0).
  final Map<int, int> placements;

  /// Matches the player finished last in (their place equals the match's
  /// number of players). In a two-player match second is also last.
  final int lastPlaces;

  /// Matches the player did not win.
  final int losses;

  /// Matches the player withdrew from (they count as last place).
  final int withdrawals;

  /// The player's average place, null without matches.
  final double? averageRank;

  /// The newest of these matches, null without matches.
  final LastMatchSummary? lastMatch;

  /// Points from every finished match, like the standings count them
  /// (decision 08, 2026-12-06): matches with a computer player included,
  /// the final left out (its winner is the champion), cancelled
  /// tournaments included. This differs from the numbers above, which skip
  /// computer matches; with the tournament filter it equals the player's
  /// points in that tournament's standings.
  final int totalPoints;

  const PlayerInsights({
    required this.matches,
    required this.wins,
    required this.matchesWithCounts,
    required this.captures,
    required this.timesCaptured,
    required this.sixes,
    required this.rolls,
    required this.modes,
    required this.opponents,
    this.titles = const [],
    this.streak = const WinStreak(current: 0, best: 0),
    this.tournaments = const [],
    this.placements = const {},
    this.lastPlaces = 0,
    this.losses = 0,
    this.withdrawals = 0,
    this.averageRank,
    this.lastMatch,
    this.totalPoints = 0,
  });

  /// How many times the player finished in [rank] (1 to 4).
  int placementCount(int rank) => placements[rank] ?? 0;

  /// The opponent who finished above this player most often: at least
  /// [nemesisMinMatches] matches together and more often above than below.
  HeadToHeadRecord? get nemesis {
    HeadToHeadRecord? worst;
    for (final rival in opponents) {
      if (BotPlayers.isBot(rival.opponentId) ||
          rival.matches < nemesisMinMatches ||
          rival.behind <= rival.ahead) {
        continue;
      }
      if (worst == null) {
        worst = rival;
        continue;
      }
      final margin = rival.behind - rival.ahead;
      final worstMargin = worst.behind - worst.ahead;
      if (margin > worstMargin ||
          (margin == worstMargin && rival.behind > worst.behind)) {
        worst = rival;
      }
    }
    return worst;
  }

  static const int nemesisMinMatches = 2;

  int get winRate => matches == 0 ? 0 : (wins * 100 / matches).round();
}

/// Reads [PlayerInsights] straight from the database (finished matches
/// only; cancelled and open matches never count).
abstract interface class PlayerInsightsService {
  /// All finished matches, or only [tournamentId]'s.
  Future<PlayerInsights> load(String playerId, {String? tournamentId});
}
