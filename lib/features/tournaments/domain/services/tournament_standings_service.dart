import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/tournament_players/domain/entities/tournament_player.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_calculator.dart';

class TournamentStandingsSnapshot {
  final List<Match> matches;
  final List<TournamentStanding> standings;

  /// Who won the tournament's final, once it is finished.
  final String? finalWinnerId;

  const TournamentStandingsSnapshot({
    required this.matches,
    required this.standings,
    this.finalWinnerId,
  });

  /// The tournament's final, unless there is none or it was cancelled.
  Match? get finalMatch => matches
      .where((match) => match.isFinal && match.status != MatchStatus.cancelled)
      .firstOrNull;

  /// Matches that were not cancelled (a cancelled match never counts).
  int get countedMatches =>
      matches.where((match) => match.status != MatchStatus.cancelled).length;

  int get completedMatches =>
      matches.where((match) => match.status == MatchStatus.finished).length;

  /// Finished matches whose points are in the standings (the final's are
  /// not).
  int get rankedMatches => matches
      .where((match) => match.status == MatchStatus.finished && !match.isFinal)
      .length;
}

class TournamentStandingsService {
  final MatchRepository matchRepository;
  final MatchPlayerRepository matchPlayerRepository;
  final TournamentStandingsCalculator calculator;

  const TournamentStandingsService({
    required this.matchRepository,
    required this.matchPlayerRepository,
    this.calculator = const TournamentStandingsCalculator(),
  });

  Future<TournamentStandingsSnapshot> load({
    required String tournamentId,
    required List<TournamentPlayer> participants,
    Map<String, String> playerNames = const {},
  }) async {
    final matches = await matchRepository.getTournamentMatches(tournamentId);

    // One query for all finished matches (not one per match).
    final results = await matchPlayerRepository
        .getFinishedTournamentMatchPlayers(tournamentId);

    final standings = calculator.calculate(
      participantIds: participants.map((player) => player.playerId).toList(),
      matches: matches,
      matchPlayers: results,
      playerNames: playerNames,
    );

    final finalMatch = matches
        .where((m) => m.isFinal && m.status == MatchStatus.finished)
        .firstOrNull;
    final winner = finalMatch == null
        ? null
        : results
              .where((r) => r.matchId == finalMatch.id && r.rank == 1)
              .firstOrNull
              ?.playerId;

    return TournamentStandingsSnapshot(
      matches: List.unmodifiable(matches),
      standings: standings,
      finalWinnerId: winner,
    );
  }
}
