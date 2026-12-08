import 'package:ludo_rank/core/errors/user_facing_error.dart';
import 'package:ludo_rank/core/transactions/transaction_runner.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/tournament_players/domain/repositories/tournament_player_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_lifecycle_service.dart';
import '../entities/match.dart';
import '../entities/match_status.dart';
import '../entities/seat_colors.dart';

import '../repositories/match_repository.dart';

class CreateMatch {
  final MatchRepository matchRepository;
  final MatchPlayerRepository matchPlayerRepository;

  /// Optional so the use case can be tested without tournaments.
  /// When given, closed tournaments reject new matches and the first
  /// match moves the tournament to Running.
  final TournamentLifecycleService? tournamentLifecycle;

  /// Optional for the same reason. When given, every player must already
  /// be a member of the match's tournament (standings only count members).
  final TournamentPlayerRepository? tournamentPlayerRepository;

  /// Saves the match, its players and the tournament status together.
  /// If any step fails (or the app is killed mid-way) nothing is saved,
  /// so there is never a match without players.
  final TransactionRunner transactionRunner;

  CreateMatch({
    required this.matchRepository,
    required this.matchPlayerRepository,
    this.tournamentLifecycle,
    this.tournamentPlayerRepository,
    this.transactionRunner = const NoTransactionRunner(),
  });

  Future<void> call({
    required Match match,
    required List<MatchPlayer> players,
  }) async {
    _validateMatch(match);
    _validatePlayers(match, players);

    await transactionRunner.run(() async {
      await tournamentLifecycle?.ensureCanCreateMatch(
        match.tournamentId,
        gameMode: match.gameMode,
      );
      await _ensurePlayersAreMembers(match, players);
      await _ensureFinalRules(match);

      await matchRepository.create(match);
      await matchPlayerRepository.addPlayers(players);

      await tournamentLifecycle?.markRunning(match.tournamentId);
    });
  }

  /// The final closes the tournament's regular play:
  /// - one final per tournament (a cancelled one can be made again);
  /// - it needs a running tournament with at least one finished regular
  ///   match and no regular match still open, so the standings that chose
  ///   the finalists cannot change any more;
  /// - once a final exists (not cancelled), no more regular matches.
  Future<void> _ensureFinalRules(Match match) async {
    final matches = await matchRepository.getTournamentMatches(
      match.tournamentId,
    );
    final hasFinal = matches.any(
      (other) => other.isFinal && other.status != MatchStatus.cancelled,
    );
    if (!match.isFinal) {
      if (hasFinal) {
        throw UserFacingError(
          'البطولة دي ليها نهائي، مينفعش تزوّد مباريات عادية بعده.',
        );
      }
      return;
    }
    if (hasFinal) {
      throw UserFacingError('البطولة دي ليها نهائي خلاص.');
    }
    final status = await tournamentLifecycle?.statusOf(match.tournamentId);
    if (status != null && status != TournamentStatus.running) {
      throw UserFacingError('النهائي بيتعمل والبطولة شغالة بس.');
    }
    final regular = matches.where((other) => !other.isFinal);
    if (regular.any(
      (other) =>
          other.status == MatchStatus.pending ||
          other.status == MatchStatus.playing,
    )) {
      throw UserFacingError(
        'فيه مباريات لسه ما خلصتش. خلّصها أو الغيها قبل النهائي.',
      );
    }
    if (!regular.any((other) => other.status == MatchStatus.finished)) {
      throw UserFacingError(
        'النهائي بيتعمل بعد ما مباراة واحدة على الأقل تخلص.',
      );
    }
  }

  Future<void> _ensurePlayersAreMembers(
    Match match,
    List<MatchPlayer> players,
  ) async {
    final repository = tournamentPlayerRepository;
    if (repository == null) return;

    final members = (await repository.getTournamentPlayers(
      match.tournamentId,
    )).map((member) => member.playerId).toSet();

    for (final player in players) {
      // Computer players fill seats without joining the tournament.
      if (BotPlayers.isBot(player.playerId)) continue;
      if (!members.contains(player.playerId)) {
        throw ArgumentError(
          'اللاعب ${player.playerId} ليس مشتركًا في هذه البطولة.',
        );
      }
    }
  }

  void _validateMatch(Match match) {
    if (!match.limit.isValid || !match.limit.isSingle) {
      throw ArgumentError('حد المباراة غير صالح.');
    }
    if (match.gameMode == null) {
      throw ArgumentError('نمط اللعب "${match.gameModeId}" غير معروف.');
    }

    const allowedPlayersCount = {2, 3, 4};

    if (!allowedPlayersCount.contains(match.playersCount)) {
      throw ArgumentError('عدد اللاعبين في المباراة يجب أن يكون 2 أو 3 أو 4.');
    }

    if (match.startingSeat < 1 || match.startingSeat > match.playersCount) {
      throw ArgumentError(
        'مقعد البداية ${match.startingSeat} غير صالح لهذه المباراة.',
      );
    }

    // Stored only when it differs from the default (null), and only a
    // colour set this match may play.
    final colors = SeatColors.decode(match.seatColors, match.playersCount);
    if (colors == null ||
        (match.seatColors != null &&
            SeatColors.encode(colors, match.playersCount) == null)) {
      throw ArgumentError('ألوان المقاعد "${match.seatColors}" غير صالحة.');
    }
  }

  void _validatePlayers(Match match, List<MatchPlayer> players) {
    if (players.length != match.playersCount) {
      throw ArgumentError(
        'عدد اللاعبين المختارين (${players.length}) '
        'لا يطابق عدد لاعبي المباراة (${match.playersCount}).',
      );
    }

    if (match.isFinal &&
        players.any((player) => BotPlayers.isBot(player.playerId))) {
      throw UserFacingError('النهائي للاعبين البطولة بس، من غير كمبيوتر.');
    }

    if (players.every((player) => BotPlayers.isBot(player.playerId))) {
      throw UserFacingError('لازم لاعب واحد على الأقل يبقى مش الكمبيوتر.');
    }

    final playerIds = players.map((player) => player.playerId).toSet();

    if (playerIds.length != players.length) {
      throw ArgumentError('لا يمكن تكرار نفس اللاعب داخل المباراة.');
    }

    final matchIds = players.map((player) => player.matchId).toSet();

    if (matchIds.length != 1 || matchIds.first != match.id) {
      throw ArgumentError(
        'جميع لاعبي المباراة يجب أن يكونوا مرتبطين بنفس المباراة.',
      );
    }

    final seats = players.map((player) => player.seat).toSet();

    if (seats.length != players.length) {
      throw ArgumentError('لا يمكن تكرار رقم المقعد داخل المباراة.');
    }

    for (final player in players) {
      if (player.seat < 1 || player.seat > match.playersCount) {
        throw ArgumentError(
          'رقم المقعد ${player.seat} غير صالح لهذه المباراة.',
        );
      }
    }
  }
}
