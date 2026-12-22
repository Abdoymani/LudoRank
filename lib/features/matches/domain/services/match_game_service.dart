import 'dart:math';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_lifecycle_service.dart';

import 'package:ludo_rank/core/transactions/transaction_runner.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/game_result.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_state_normalizer.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';

import '../entities/match.dart';
import '../entities/match_status.dart';
import '../entities/seat_colors.dart';
import '../repositories/match_actions_repository.dart';
import '../repositories/match_game_state_repository.dart';
import '../repositories/match_record_repository.dart';
import '../repositories/match_repository.dart';
import 'match_game_session.dart';
import 'match_points_calculator.dart';
import 'match_recorder.dart';

import 'match_game_state_validator.dart';

/// Connects a persisted Match with the runtime LudoGameEngine.
///
/// Responsibilities:
/// - Load Match
/// - Load MatchPlayers
/// - Build runtime LudoPlayers
/// - Start LudoGameEngine
/// - Persist Match status
/// - Convert GameResult -> MatchPlayer rank/points
/// - Mark Match as finished
///
/// Explicitly NOT responsible for:
/// - Dice rules
/// - Token movement
/// - Capture rules
/// - Safe cells
/// - Home Lane
/// - Exact finish
/// - Turn rules
///
/// Those belong exclusively to LudoGameEngine.
class MatchGameService {
  final MatchRepository matchRepository;
  final MatchPlayerRepository matchPlayerRepository;
  final MatchPointsCalculator pointsCalculator;
  final MatchGameStateRepository gameStateRepository;

  /// Saves the players' points, the finished status and the snapshot
  /// removal as one unit when a match completes.
  final TransactionRunner transactionRunner;

  /// Keeps the match log and each player's counts when a match finishes
  /// (in the result transaction). Null in tests that do not need it.
  final MatchRecordRepository? recordRepository;

  /// Records matches so they can be replayed. Null in tests that do not
  /// need it: nothing is recorded.
  final MatchActionsRepository? actionsRepository;

  /// The phone's switch, read when a match starts. A started match goes on
  /// as it began, recorded or not.
  final bool Function() isRecordingOn;

  static bool _always() => true;

  /// Optional (tests can leave it out): ends the tournament when its
  /// final is finished.
  final TournamentLifecycleService? tournamentLifecycle;

  /// Where non-fatal problems are reported. The app passes `debugPrint`;
  /// tests can leave it out.
  final void Function(String message) log;

  const MatchGameService({
    this.recordRepository,
    this.actionsRepository,
    this.isRecordingOn = _always,
    required this.matchRepository,
    required this.matchPlayerRepository,
    this.tournamentLifecycle,
    this.pointsCalculator = const MatchPointsCalculator(),
    required this.gameStateRepository,
    this.transactionRunner = const NoTransactionRunner(),
    this.log = _ignoreLog,
  });

  /// Starts a match and returns its runtime session.
  ///
  /// playerNames:
  ///     Key   = Player.id
  ///     Value = Player.name
  ///
  /// MatchPlayer intentionally does not own the display name,
  /// so the runtime layer receives it explicitly.
  Future<MatchGameSession> startMatch({
    required String matchId,
    required Map<String, String> playerNames,
    Random? random,
  }) {
    // One transaction, like the result and [CancelMatch]: a match cancelled
    // while it loads is never put back to Playing.
    return transactionRunner.run(
      () => _startMatch(
        matchId: matchId,
        playerNames: playerNames,
        random: random,
      ),
    );
  }

  Future<MatchGameSession> _startMatch({
    required String matchId,
    required Map<String, String> playerNames,
    Random? random,
  }) async {
    final match = await matchRepository.getById(matchId);

    if (match == null) {
      throw StateError('المباراة $matchId غير موجودة.');
    }

    if (match.status != MatchStatus.pending) {
      throw StateError('لا يمكن بدء المباراة إلا إذا كانت حالتها Pending.');
    }

    final matchPlayers = await matchPlayerRepository.getMatchPlayers(matchId);

    _validateMatchPlayers(
      match: match,
      matchPlayers: matchPlayers,
      playerNames: playerNames,
    );

    if (SeatColors.decode(match.seatColors, match.playersCount) == null) {
      throw StateError(
        'ألوان المقاعد "${match.seatColors}" غير معروفة في النسخة دي من التطبيق.',
      );
    }

    final ludoPlayers = _buildLudoPlayers(
      match: match,
      matchPlayers: matchPlayers,
      playerNames: playerNames,
    );

    final gameMode = match.gameMode;

    if (gameMode == null) {
      throw StateError(
        'نمط اللعب "${match.gameModeId}" غير معروف في النسخة دي من التطبيق.',
      );
    }

    final initialState = LudoGameState.initial(
      players: ludoPlayers,
      rules: gameMode.rules,
      limit: match.limit,
      startingSeat: match.startingSeat,
    );

    final engine = LudoGameEngine(initialState: initialState, random: random);

    engine.startGame();

    final playingMatch = match.copyWith(
      status: MatchStatus.playing,
      updatedAt: DateTime.now(),
    );

    final recordingTo = isRecordingOn() ? actionsRepository : null;
    final session = MatchGameSession(
      match: playingMatch,
      matchPlayers: matchPlayers,
      engine: engine,
      recorder: recordingTo == null ? null : MatchRecorder(),
    );

    // نحفظ الحالة الابتدائية قبل اعتماد المباراة كـ Playing.
    await saveSnapshot(session: session);
    await recordingTo?.start(matchId, session.state);

    // لا نغيّر حالة المباراة إلى Playing إلا بعد نجاح الحفظ.
    await matchRepository.update(playingMatch);

    return session;
  }

  /// Restores an active match from its persisted game snapshot.
  ///
  /// The saved state is validated before creating the runtime session.
  /// The engine is initialized directly from the saved state.
  ///
  /// When the snapshot is a finished game (the app closed after the last
  /// move but before the result was saved), the returned session is already
  /// finished: the caller completes it with [completeMatch] instead of
  /// replaying the last move.
  ///
  /// IMPORTANT:
  /// Do not call engine.startGame() here.
  /// Doing so would reset the restored game state.
  Future<MatchGameSession> resumeMatch({required String matchId}) async {
    // 1. Load the persisted match.
    final match = await matchRepository.getById(matchId);

    if (match == null) {
      throw StateError('المباراة $matchId غير موجودة.');
    }

    // 2. Only an active match can be resumed.
    if (match.status != MatchStatus.playing) {
      throw StateError('لا يمكن استعادة المباراة إلا إذا كانت حالتها Playing.');
    }

    // 3. Load persisted match players.
    final matchPlayers = await matchPlayerRepository.getMatchPlayers(matchId);

    // 4. Load the saved engine state.
    final loadedState = await gameStateRepository.loadGameState(matchId);

    if (loadedState == null) {
      throw StateError('لا توجد Snapshot محفوظة للمباراة $matchId.');
    }

    // Derived fields (safe/normal, homeEntryPending, token ids) are
    // recomputed so an older snapshot never locks the match.
    final savedState = LudoGameStateNormalizer.normalize(loadedState);

    // 5. Validate consistency between Match, MatchPlayers and Snapshot.
    if (savedState.isFinished) {
      const MatchGameStateValidator().validateFinished(
        match: match,
        matchPlayers: matchPlayers,
        state: savedState,
      );
    } else {
      const MatchGameStateValidator().validate(
        match: match,
        matchPlayers: matchPlayers,
        state: savedState,
      );
    }

    // 6. Restore the engine directly from the saved state.
    // Do NOT call startGame().
    final engine = LudoGameEngine(initialState: savedState);

    // 7. Return the restored runtime session.
    return MatchGameSession(
      match: match,
      matchPlayers: matchPlayers,
      engine: engine,
      recorder: await _resumeRecording(match.id, savedState),
    );
  }

  /// Goes on recording a match that was recorded from its start up to
  /// [state]. Otherwise null: the match goes on without a recording, and
  /// what is left of a broken one is removed with the result.
  Future<MatchRecorder?> _resumeRecording(
    String matchId,
    LudoGameState state,
  ) async {
    try {
      final recording = await actionsRepository?.load(matchId);
      if (recording == null) return null;
      if (recording.endsOn(state)) {
        return MatchRecorder(
          savedActions: recording.actions.length,
          savedPlaySeconds: recording.playSeconds,
        );
      }
      log('The recording of $matchId does not lead to its board: stopped');
    } catch (e) {
      // Whatever is wrong with a recording, the match itself goes on.
      log('The recording of $matchId cannot go on: $e');
    }
    return null;
  }

  /// Returns the current GameResult from the running session.
  ///
  /// This method does not persist anything.
  GameResult getResult(MatchGameSession session) {
    return session.result;
  }

  /// Saves the current stable state of an active match.
  ///
  /// This method does not modify the engine or match status.
  Future<void> saveSnapshot({required MatchGameSession session}) async {
    if (session.match.status != MatchStatus.playing) {
      throw StateError('لا يمكن حفظ Snapshot إلا لمباراة حالتها Playing.');
    }

    if (!session.isStarted) {
      throw StateError('لا يمكن حفظ Snapshot قبل بدء LudoGameEngine.');
    }

    const MatchGameStateValidator().validate(
      match: session.match,
      matchPlayers: session.matchPlayers,
      state: session.state,
    );

    await _saveBoard(session);
  }

  /// Saves the board together with the actions that led to it, or neither.
  Future<void> _saveBoard(MatchGameSession session) async {
    final state = session.state;
    final actions = session.recorder?.unsaved;

    if (actions == null || actions.actions.isEmpty) {
      await gameStateRepository.saveGameState(
        matchId: session.match.id,
        state: state,
      );
      return;
    }

    await transactionRunner.run(() async {
      await gameStateRepository.saveGameState(
        matchId: session.match.id,
        state: state,
      );
      await actionsRepository?.append(session.match.id, actions);
    });
    session.recorder?.markSaved(actions);
  }

  /// Saves the final (finished) board of a match that is still Playing.
  ///
  /// Written right before the result transaction, so if the app closes in
  /// between, [resumeMatch] restores the finished board and the result is
  /// saved then, instead of the players replaying the last move.
  Future<void> saveFinalSnapshot({required MatchGameSession session}) async {
    if (!session.isFinished) {
      throw StateError('لا يمكن حفظ Snapshot نهائية قبل انتهاء اللعبة.');
    }

    const MatchGameStateValidator().validateFinished(
      match: session.match,
      matchPlayers: session.matchPlayers,
      state: session.state,
    );

    await _saveBoard(session);
  }

  /// Completes a running match using the result produced by
  /// the current LudoGameEngine.
  ///
  /// The engine MUST already be finished.
  Future<List<MatchPlayer>> completeMatch(MatchGameSession session) async {
    if (!session.isFinished) {
      throw StateError('لا يمكن إنهاء Match قبل انتهاء LudoGameEngine.');
    }

    final result = session.result;

    try {
      await saveFinalSnapshot(session: session);
    } catch (e) {
      // Only a safety net for a crash before the result is saved; the
      // result transaction below is what matters, so keep going.
      log('Final snapshot was not saved for ${session.match.id}: $e');
    }

    return completeMatchFromResult(session: session, result: result);
  }

  /// Persists an already completed GameResult.
  ///
  /// This method exists intentionally because it gives us a clean
  /// boundary between:
  ///
  /// LudoGameEngine
  ///     ↓
  /// GameResult
  ///     ↓
  /// MatchGameService
  ///
  /// It is also deterministic and easy to test.
  Future<List<MatchPlayer>> completeMatchFromResult({
    required MatchGameSession session,
    required GameResult result,
  }) async {
    if (!result.isFinished) {
      throw StateError('GameResult ليس مكتملًا.');
    }

    // The status is read in the same transaction that changes it, so a
    // match cancelled at the same moment (see [CancelMatch]) is refused
    // here instead of ending up cancelled with points.
    return transactionRunner.run(
      () => _saveResult(session: session, result: result),
    );
  }

  Future<List<MatchPlayer>> _saveResult({
    required MatchGameSession session,
    required GameResult result,
  }) async {
    final match = await matchRepository.getById(session.match.id);

    if (match == null) {
      throw StateError('المباراة ${session.match.id} غير موجودة.');
    }

    if (match.status != MatchStatus.playing) {
      throw StateError('لا يمكن إنهاء المباراة إلا إذا كانت حالتها Playing.');
    }

    final storedMatchPlayers = await matchPlayerRepository.getMatchPlayers(
      match.id,
    );

    _validateCompletedResult(
      match: match,
      matchPlayers: storedMatchPlayers,
      result: result,
      endedByLimit: session.state.endedByLimit,
    );

    final updatedPlayers = <MatchPlayer>[];

    for (final matchPlayer in storedMatchPlayers) {
      final playerResult = result.getPlayerResult(matchPlayer.playerId);

      if (playerResult == null) {
        throw StateError('لا توجد نتيجة للاعب ${matchPlayer.playerId}.');
      }

      final points = pointsCalculator.calculate(
        playersCount: match.playersCount,
        rank: playerResult.rank,
      );

      updatedPlayers.add(
        matchPlayer.copyWith(
          rank: playerResult.rank,
          points: points,
          finished: playerResult.finished,
          withdrawn: playerResult.withdrawn,
        ),
      );
    }

    final finishedMatch = match.copyWith(
      status: MatchStatus.finished,
      updatedAt: DateTime.now(),
    );

    // Points, ranks, the finished status and the snapshot removal are saved
    // together: a crash leaves either the playing match (with its final
    // snapshot) or the finished match, never points on a playing match.
    await matchPlayerRepository.updateMatchPlayers(updatedPlayers);
    await matchRepository.update(finishedMatch);
    // The final decides the champion: the tournament ends with it.
    if (match.isFinal) {
      await tournamentLifecycle?.finishAfterFinal(match.tournamentId);
    }
    await recordRepository?.saveRecord(matchId: match.id, state: session.state);
    final recorder = session.recorder;
    if (recorder == null) {
      await actionsRepository?.clear(match.id);
    } else {
      // Empty unless saving the final board failed just before.
      await actionsRepository?.append(match.id, recorder.unsaved);
    }
    await gameStateRepository.clearGameState(match.id);

    return List.unmodifiable(updatedPlayers);
  }

  List<LudoPlayer> _buildLudoPlayers({
    required Match match,
    required List<MatchPlayer> matchPlayers,
    required Map<String, String> playerNames,
  }) {
    final sortedPlayers = [...matchPlayers]
      ..sort((a, b) => a.seat.compareTo(b.seat));

    return sortedPlayers
        .map(
          (matchPlayer) => LudoPlayer(
            id: 'ludo-${matchPlayer.playerId}',
            playerId: matchPlayer.playerId,
            name: playerNames[matchPlayer.playerId]!,
            color: match.colorOfSeat(matchPlayer.seat),
            seat: matchPlayer.seat,
            tokens: _createInitialTokens(playerId: matchPlayer.playerId),
            isBot: BotPlayers.isBot(matchPlayer.playerId),
          ),
        )
        .toList(growable: false);
  }

  List<LudoToken> _createInitialTokens({required String playerId}) {
    return List.generate(
      4,
      (index) => LudoToken(
        id: '$playerId-token-$index',
        playerId: playerId,
        tokenIndex: index,
        position: const Position(row: 0, column: 0),
        positionInPath: -1,
        state: LudoTokenState.initial,
      ),
      growable: false,
    );
  }

  void _validateMatchPlayers({
    required Match match,
    required List<MatchPlayer> matchPlayers,
    required Map<String, String> playerNames,
  }) {
    if (match.playersCount < 2 || match.playersCount > 4) {
      throw StateError('عدد لاعبي المباراة يجب أن يكون 2 أو 3 أو 4.');
    }

    if (matchPlayers.length != match.playersCount) {
      throw StateError('عدد MatchPlayers لا يطابق playersCount.');
    }

    final playerIds = <String>{};
    final seats = <int>{};

    for (final matchPlayer in matchPlayers) {
      if (matchPlayer.matchId != match.id) {
        throw StateError(
          'MatchPlayer ${matchPlayer.id} ينتمي إلى Match مختلف.',
        );
      }

      if (!playerIds.add(matchPlayer.playerId)) {
        throw StateError('اللاعب ${matchPlayer.playerId} مكرر داخل المباراة.');
      }

      if (matchPlayer.seat < 1 || matchPlayer.seat > match.playersCount) {
        throw StateError('Seat ${matchPlayer.seat} غير صالح لهذه المباراة.');
      }

      if (!seats.add(matchPlayer.seat)) {
        throw StateError('Seat ${matchPlayer.seat} مكرر.');
      }

      final name = playerNames[matchPlayer.playerId];

      if (name == null || name.trim().isEmpty) {
        throw StateError('لا يوجد اسم للاعب ${matchPlayer.playerId}.');
      }
    }
  }

  void _validateCompletedResult({
    required Match match,
    required List<MatchPlayer> matchPlayers,
    required GameResult result,
    bool endedByLimit = false,
  }) {
    if (match.playersCount < 2 || match.playersCount > 4) {
      throw StateError('عدد لاعبي المباراة يجب أن يكون 2 أو 3 أو 4.');
    }

    if (matchPlayers.length != match.playersCount) {
      throw StateError('عدد MatchPlayers لا يطابق عدد لاعبي Match.');
    }

    if (!result.isFinished) {
      throw StateError('GameResult غير مكتمل.');
    }

    // ==========================================================
    // COMPLETE PLAYER COUNT
    // ==========================================================

    if (result.players.length != match.playersCount) {
      throw StateError('GameResult لا يحتوي على ترتيب كامل للاعبين.');
    }

    // ==========================================================
    // PLAYER IDS
    // ==========================================================

    final expectedPlayerIds = matchPlayers
        .map((player) => player.playerId)
        .toSet();

    final actualPlayerIds = result.players
        .map((player) => player.playerId)
        .toSet();

    if (actualPlayerIds.length != result.players.length) {
      throw StateError('GameResult يحتوي على لاعبين مكررين.');
    }

    if (expectedPlayerIds.length != matchPlayers.length) {
      throw StateError('MatchPlayers يحتوي على لاعبين مكررين.');
    }

    if (!actualPlayerIds.containsAll(expectedPlayerIds) ||
        !expectedPlayerIds.containsAll(actualPlayerIds)) {
      throw StateError('GameResult لا يطابق لاعبي المباراة.');
    }

    // ==========================================================
    // RANKS
    // ==========================================================

    final ranks = result.players.map((player) => player.rank).toSet();

    if (ranks.length != match.playersCount) {
      throw StateError('رتب اللاعبين يجب أن تكون فريدة.');
    }

    for (var rank = 1; rank <= match.playersCount; rank++) {
      if (!ranks.contains(rank)) {
        throw StateError(
          'الرتب يجب أن تبدأ من 1 وتنتهي عند '
          '${match.playersCount}.',
        );
      }
    }

    // ==========================================================
    // WITHDRAWN PLAYERS
    // ==========================================================
    //
    // They hold the last places, never finished.
    final withdrawnPlayers = result.players
        .where((player) => player.withdrawn)
        .toList();
    final activeCount = match.playersCount - withdrawnPlayers.length;
    for (final player in withdrawnPlayers) {
      if (player.finished || player.rank <= activeCount) {
        throw StateError('اللاعب المنسحب لازم ياخد آخر مركز.');
      }
    }

    // ==========================================================
    // FINISHERS
    // ==========================================================
    //
    // Every mode ends when all but one of the players still in the match
    // finished:
    //
    // 2 players -> 1 finisher
    // 3 players -> 2 finishers
    // 4 players -> 3 finishers
    //
    // (one withdrawal from four: 2 finishers).
    final requiredFinishedPlayers = activeCount - 1;

    final finishedPlayers = result.players
        .where((player) => player.finished)
        .toList();

    final unfinishedPlayers = result.players
        .where((player) => !player.finished && !player.withdrawn)
        .toList();

    void finishersFirst() {
      for (final player in finishedPlayers) {
        if (player.rank > finishedPlayers.length) {
          throw StateError('اللاعب المنتهي لازم يكون قبل اللي ما خلصوش.');
        }
      }
    }

    // The length limit ended the match: whoever finished holds the top
    // ranks, and everyone else follows, ranked by progress.
    if (endedByLimit) {
      if (finishedPlayers.length >= requiredFinishedPlayers) {
        throw StateError('مباراة خلصت بالحد فيها عدد منتهين كامل.');
      }
      finishersFirst();
      return;
    }

    // The last person withdrew and only computer players were left: the
    // match ended there, and they are ranked by progress.
    if (withdrawnPlayers.isNotEmpty &&
        unfinishedPlayers.length > 1 &&
        unfinishedPlayers.every((p) => BotPlayers.isBot(p.playerId))) {
      finishersFirst();
      return;
    }

    // يجب أن يكون لدينا بالضبط:
    //
    // activeCount - 1 Finished
    // 1 Unfinished (and the withdrawn players after them)
    if (finishedPlayers.length != requiredFinishedPlayers) {
      throw StateError(
        'عدد اللاعبين Finished يجب أن يكون $requiredFinishedPlayers.',
      );
    }

    if (unfinishedPlayers.length != 1) {
      throw StateError('يجب أن يكون هناك لاعب واحد فقط غير Finished.');
    }

    // ==========================================================
    // LAST PLAYER
    // ==========================================================
    //
    // اللاعب الذي لم يصل Finish يحصل تلقائيًا على آخر Rank قبل
    // المنسحبين.
    final lastPlayer = unfinishedPlayers.first;

    if (lastPlayer.rank != activeCount) {
      throw StateError(
        'اللاعب غير Finished يجب أن يحصل على '
        'آخر Rank وهو $activeCount.',
      );
    }

    // ==========================================================
    // REAL FINISHERS RANK RANGE
    // ==========================================================
    for (final player in finishedPlayers) {
      if (player.rank < 1 || player.rank > requiredFinishedPlayers) {
        throw StateError(
          'اللاعب Finished يجب أن تكون رتبته بين '
          '1 و $requiredFinishedPlayers.',
        );
      }
    }
  }
}

void _ignoreLog(String _) {}
