import 'package:drift/drift.dart' show OrderingTerm;
import 'package:ludo_rank/core/database/database.dart' show MatchActionData;
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_recording.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_actions_repository.dart';
import 'package:ludo_rank/features/matches/domain/services/match_controller.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_service.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';

import '../../../helpers/seeded_random.dart';
import '../../../helpers/test_app.dart';

/// Matches played on the app's real database through [MatchController] and
/// [MatchGameService], as the match screen does, but without its timers.
class RecordedMatchDriver {
  RecordedMatchDriver(this.app);

  final TestApp app;

  MatchGameService get service => sl<MatchGameService>();

  final controller = MatchController();
  late String matchId;
  late SeededRandom _choice;
  var _players = 0;

  Future<String> addMatch({
    int people = 2,
    int computers = 0,
    GameMode mode = GameMode.fast,
    MatchLimit limit = MatchLimit.none,
    int startingSeat = 1,
  }) async {
    await sl<AppSettings>().setRecordMatches(true);
    if (computers > 0) await sl<BotPlayerRepository>().ensure(computers);
    final players = [
      for (var i = 0; i < people; i++)
        await app.addPlayer('لاعب ${++_players}'),
      for (var i = 1; i <= computers; i++) BotPlayers.idOf(i),
    ];
    final tournament = await app.addTournament(
      'دوري',
      status: TournamentStatus.draft,
      createdAt: DateTime(2026),
      playerIds: players,
      gameModes: {mode},
    );
    return app.addMatch(
      tournament,
      playerIds: players,
      gameMode: mode,
      limit: limit,
      startingSeat: startingSeat,
    );
  }

  /// Starts [id] with the dice and the choices of [seed].
  Future<void> start(String id, {required int seed}) async {
    matchId = id;
    _choice = SeededRandom(seed + 1000);
    final players = await (app.database.select(
      app.database.matchPlayers,
    )..where((p) => p.matchId.equals(id))).get();
    controller.session = await service.startMatch(
      matchId: id,
      playerNames: {for (final p in players) p.playerId: p.playerId},
      random: SeededRandom(seed),
    );
  }

  Future<void> resume() async {
    controller.clearChoices();
    controller.session = await service.resumeMatch(matchId: matchId);
  }

  static const _bot = LudoBot(searchBudget: 60);

  /// One roll or move, without saving it.
  void act() {
    final session = controller.session!;
    if (session.state.turnState.isRolling) {
      controller.roll(session);
      return;
    }
    final moves = controller.availableMoves;
    if (session.engine.currentPlayer.isBot) {
      controller.offerAutomaticMove(_bot.chooseMove(session.state));
      controller.play(session, controller.pendingMove!);
    } else {
      controller.play(session, moves[_choice.nextInt(moves.length)]);
    }
  }

  /// Saves the board, or the result when the match is over.
  Future<void> save() => controller.session!.isFinished
      ? service.completeMatch(controller.session!)
      : service.saveSnapshot(session: controller.session!);

  Future<MatchRecording?> recording() =>
      sl<MatchActionsRepository>().load(matchId);

  Future<List<MatchActionData>> rows() =>
      (app.database.select(app.database.matchActions)
            ..where((a) => a.matchId.equals(matchId))
            ..orderBy([(a) => OrderingTerm.asc(a.seq)]))
          .get();
}
