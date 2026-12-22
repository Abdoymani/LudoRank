import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/matches/presentation/providers/roll_events.dart';

export 'package:ludo_rank/features/matches/presentation/providers/roll_events.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/database/database_checkpointer.dart';
import 'package:ludo_rank/features/matches/presentation/providers/bot_turn_driver.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_dice_presenter.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_length_clock.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_position.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_save_coordinator.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_sound_director.dart';

import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/available_rolls.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/game_result.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';

import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';

import '../../domain/entities/match.dart';
import '../../domain/entities/match_status.dart';
import '../../domain/services/match_controller.dart';
import '../../domain/services/match_game_service.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
import '../../domain/services/match_game_session.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';

/// The match screen listens to this (and to [playSeconds]). It decides when something may happen
/// (a save, an animation, leaving) and in what order; the parts do the
/// work: [MatchController] choices and plays, [MatchSaveCoordinator]
/// saves, [BotTurnDriver], [MatchLengthClock], [MatchDicePresenter] and
/// [MatchSoundDirector].
class MatchGameProvider extends ChangeNotifier {
  final MatchGameService service;

  /// Plays game sound effects. Null in tests (silent).
  final GameSoundPlayer? sounds;
  final MatchSoundDirector _soundDirector;

  final MatchController _controller = MatchController();

  late final MatchSaveCoordinator _saves;

  late final MatchDicePresenter _dice = MatchDicePresenter(
    animationDuration: diceAnimationDuration,
    onChanged: notifyListeners,
  );

  MatchGameSession? get _session => _controller.session;

  MatchStatus? _matchStatus;

  final List<MatchPlayer> _completedPlayers = [];

  // حماية من استدعاء التنفيذ التلقائي أكثر من مرة.
  bool _isAutoMoveExecuting = false;
  bool _isLoading = false;

  String? _error;

  /// Pause between showing a roll and auto-moving the only legal token,
  /// so players can see the die before the piece starts walking.
  final Duration autoMoveDelay;

  /// How long the die tumbles on the roller's card. The provider owns this
  /// timing: input waits for it, and the automatic move after a roll waits
  /// at least this long ([autoMoveDelay] is raised to it). Zero turns the
  /// animation off. Saving is never delayed by it.
  final Duration diceAnimationDuration;

  /// The phone's auto-move switch, read each time: it can change while the
  /// match is open. The computer's own moves do not depend on it.
  final bool Function() isAutoMoveOn;

  static bool _always() => true;

  bool _disposed = false;

  MatchGameProvider({
    required this.service,
    this.sounds,
    this.autoMoveDelay = Duration.zero,
    this.diceAnimationDuration = Duration.zero,
    this.isAutoMoveOn = _always,
    DatabaseCheckpointer? checkpointer,
  }) : _soundDirector = MatchSoundDirector(sounds) {
    _saves = MatchSaveCoordinator(
      write: (session) => service.saveSnapshot(session: session),
      onStarted: notifyListeners,
      checkpointer: checkpointer,
    );
  }

  bool get isDisposed => _disposed;

  RollNotice? get rollNotice => _dice.notice;

  /// The roll being animated, or null.
  DiceRollAnimation? get diceRoll => _dice.roll;

  bool get isDiceRolling => diceRoll != null;

  // The board is animating a move or a captured token going home.
  bool _boardAnimating = false;

  bool get isBoardAnimating => _boardAnimating;

  /// True while an animation must finish before the next tap or roll, and
  /// once the players chose to leave.
  bool get isInputLocked => isDiceRolling || _boardAnimating || _leaving;

  bool _leaving = false;

  /// The players chose to pause or cancel, and the last save (or the
  /// cancel) is running: nothing more is played or retried, so nothing is
  /// written after they left. See [setLeaving].
  bool get isLeaving => _leaving;

  /// The page sets it when leaving starts, and clears it if the match goes
  /// on (the cancel failed, or the match had just finished).
  void setLeaving(bool value) {
    if (_leaving == value) return;
    _leaving = value;
    notifyListeners();
  }

  /// Called by the board when a move (and a captured token going home)
  /// starts and when it has finished.
  void setBoardAnimating(bool value) {
    if (_boardAnimating == value) return;
    _boardAnimating = value;
    notifyListeners();
  }

  /// Wait before the automatic move after a roll: never shorter than the
  /// dice animation.
  Duration get _autoMoveDelayAfterRoll => diceAnimationDuration > autoMoveDelay
      ? diceAnimationDuration
      : autoMoveDelay;

  MoveOption? _automaticMove() =>
      isBotTurn || isAutoMoveOn() ? _controller.automaticMove() : null;

  /// Waits for an in-flight snapshot save (used before leaving the match).
  Future<void> waitForPendingSave() => _saves.waitForPending();

  @override
  void notifyListeners() {
    // Async saves can finish after the page closed; never touch a disposed
    // notifier.
    if (_disposed) return;
    super.notifyListeners();
    _botDriver.schedule();
  }

  // ============================================================
  // COMPUTER PLAYERS
  // ============================================================

  late final BotTurnDriver _botDriver = BotTurnDriver(
    session: () => _session,
    mayAct: () => _botMayAct,
    onRoll: () => unawaited(rollDice(byBot: true)),
    onMove: (move) {
      _controller.offerAutomaticMove(move);
      notifyListeners();
    },
  );

  /// See [BotTurnDriver.bot].
  set bot(LudoBot value) => _botDriver.bot = value;

  /// It is a computer player's turn (it rolls and moves on its own).
  bool get isBotTurn {
    final player = currentPlayer;
    return player != null && player.isBot && !isGameFinished;
  }

  bool get _botMayAct =>
      !_disposed &&
      _running &&
      isBotTurn &&
      _session != null &&
      !isLoading &&
      !isInputLocked &&
      !isSnapshotSaveBlocked &&
      _controller.pendingMove == null &&
      !_isAutoMoveExecuting;

  // ============================================================
  // LENGTH LIMIT CLOCK
  // ============================================================

  // A failed save blocks play until it is retried: that time is nobody's
  // turn, so it does not count (decision 08, 2026-12-17).
  late final MatchLengthClock _clock = MatchLengthClock(
    session: () => _session,
    isPaused: () => hasSnapshotSaveError,
    onLastTurn: notifyListeners,
  );

  bool _running = false;

  /// Seconds of play counted toward a time limit, for the limit chip.
  ValueListenable<int> get playSeconds => _clock.playSeconds;

  /// The match length limit, if any.
  MatchLimit get limit => _session?.state.limit ?? MatchLimit.none;

  /// Full rounds played so far.
  int get roundsPlayed => _session?.state.record.rounds ?? 0;

  /// The limit was reached: this turn is the last one.
  bool get isLastTurn {
    final state = _session?.state;
    return state != null && !state.isFinished && state.limitReached;
  }

  /// Whether the match ended because its limit was reached.
  bool get endedByLimit => _session?.state.endedByLimit ?? false;

  /// The page calls this when it is shown or hidden (app in the
  /// background, pause sheet open). Time counts, and the computer plays,
  /// only while it runs.
  void setRunning(bool running) {
    final changed = _running != running;
    _running = running;
    // The board holds an offered automatic move while the match does not
    // run, and plays it when it runs again.
    if (changed && _controller.pendingMove != null) notifyListeners();
    _syncClock();
    // The computer waits while the match is hidden (leave sheet, app in
    // the background) and goes on when it is back.
    if (!running) {
      _botDriver.cancel();
    } else {
      _botDriver.schedule();
    }
  }

  void _syncClock() => _clock.sync(running: _running && !_disposed);

  @override
  void dispose() {
    _botDriver.cancel();
    _clock.dispose();
    _disposed = true;
    _saves.dispose();
    _dice.dispose();
    _soundDirector.dispose();
    super.dispose();
  }

  // ============================================================
  // CONSTRUCTOR AND DESTRUCTOR isAutoMove
  // ======================================
  MoveOption? get pendingAutoMove => _controller.pendingMove;

  bool get isAutoMoveExecuting => _isAutoMoveExecuting;

  // ============================================================
  // SESSION
  // ============================================================

  MatchGameSession? get session => _session;

  /// Match metadata snapshot.
  ///
  /// IMPORTANT:
  /// status هنا هو الـ snapshot الأصلي الموجود داخل Session.
  /// استخدم [matchStatus] لمعرفة الـ lifecycle الحالي.
  Match? get match => _session?.match;

  // ============================================================
  // GAME STATE
  // ============================================================

  LudoGameState? get state => _session?.state;

  List<LudoPlayer> get players {
    return _session?.state.players ?? const <LudoPlayer>[];
  }

  List<LudoPlayer>? _boardSource;
  List<String> _boardWithdrawn = const [];
  List<LudoPlayer> _boardPlayers = const [];

  /// [players] as the board draws them: a player who withdrew has no
  /// tokens on it. The same list comes back until the board changes, so
  /// the board does not rebuild for nothing.
  List<LudoPlayer> get boardPlayers {
    final state = _session?.state;
    if (state == null) return const <LudoPlayer>[];
    final withdrawn = state.withdrawnPlayerIds;
    if (withdrawn.isEmpty) return state.players;
    if (identical(_boardSource, state.players) &&
        _boardWithdrawn.length == withdrawn.length) {
      return _boardPlayers;
    }
    _boardSource = state.players;
    _boardWithdrawn = withdrawn;
    _boardPlayers = List.unmodifiable([
      for (final player in state.players)
        withdrawn.contains(player.playerId)
            ? player.copyWith(tokens: const [])
            : player,
    ]);
    return _boardPlayers;
  }

  LudoPlayer? get currentPlayer {
    return _session?.engine.currentPlayer;
  }

  /// The rules of the open match (Fast until a match is loaded).
  GameRules get rules => _session?.state.rules ?? GameRules.fast;

  String? get currentPlayerId {
    return _session?.currentPlayerId;
  }

  // ============================================================
  // TURN
  // ============================================================

  TurnState? get turnState {
    return _session?.engine.state.turnState;
  }

  AvailableRolls get availableRolls => _controller.availableRolls;

  List<MoveOption> get availableMoves => _controller.availableMoves;

  /// See [MatchController.selectedMoveDestinations].
  Map<Position, List<MoveOption>> get selectedMoveDestinations =>
      _controller.selectedMoveDestinations;

  int? rollValueForMove(MoveOption move) => _controller.rollValueForMove(move);

  /// Executes the exact legal option selected on the board.
  Future<void> handleBoardMoveTap(MoveOption move) async {
    if (isBotTurn || !_controller.isLegal(move)) return;
    await executeMove(move);
  }

  bool get isSavingSnapshot => _saves.isSaving;

  bool get hasSnapshotSaveError => _saves.unsaved != null;

  /// The match is on screen with nothing over it (see [setRunning]).
  /// The page holds an offered automatic move while it is not.
  bool get isRunning => _running;

  /// True when the failed save held only the play time, not a new board.
  bool get onlyPlayTimeUnsaved => _saves.unsaved == UnsavedPart.playTime;

  bool get isSnapshotSaveBlocked => _saves.isBlocked;

  // ============================================================
  // RESULT
  // ============================================================

  /// Final GameResult.
  ///
  /// قبل انتهاء اللعبة:
  /// null
  ///
  /// بعد انتهاء الـ Engine:
  /// يحتوي على ترتيب اللاعبين.
  GameResult? get result {
    final currentSession = _session;

    if (currentSession == null || !currentSession.isFinished) {
      return null;
    }

    return currentSession.result;
  }

  List<MatchPlayer> get completedPlayers {
    return List.unmodifiable(_completedPlayers);
  }

  // ============================================================
  // UI STATE
  // ============================================================

  MatchStatus? get matchStatus => _matchStatus;

  String? get selectedTokenId => _controller.selectedTokenId;
  int? get selectedRollSequence => _controller.selectedRollSequence;

  bool get isLoading => _isLoading;

  String? get error => _error;

  // ============================================================
  // STATUS HELPERS
  // ============================================================

  bool get isStarted {
    return _session?.isStarted ?? false;
  }

  /// هل محرك Ludo انتهى بالفعل؟
  ///
  /// قد تكون true بينما ما زلنا نحفظ النتيجة في DB.
  bool get isGameFinished {
    return _session?.isFinished ?? false;
  }

  /// هل Match نفسها أصبحت Finished في persistence؟
  bool get isFinished {
    return _matchStatus == MatchStatus.finished;
  }

  bool get isPlaying {
    return _matchStatus == MatchStatus.playing;
  }

  bool get canRollDice {
    return isStarted &&
        !isBotTurn &&
        !isInputLocked &&
        !isLoading &&
        !isSnapshotSaveBlocked &&
        !isGameFinished &&
        turnState?.isRolling == true;
  }

  bool get canExecuteMove {
    return isStarted &&
        !isLoading &&
        !isSnapshotSaveBlocked &&
        !isGameFinished &&
        turnState?.isPlaying == true &&
        availableMoves.isNotEmpty;
  }

  // ============================================================
  // ROLL DICE HELPERS
  // ============================================================
  AvailableRolls get selectableRolls => _controller.selectableRolls;

  // ============================================================
  // START MATCH
  // ============================================================

  /// Starts a brand-new Pending Match.
  ///
  /// Pending -> Playing
  ///
  /// This method does NOT resume an existing Playing Match.
  Future<void> startMatch({
    required String matchId,
    required Map<String, String> playerNames,
    Random? random,
  }) async {
    _setLoading(true);
    _error = null;

    _controller.clearSelection();
    _saves.reset();

    _completedPlayers.clear();

    try {
      final createdSession = await service.startMatch(
        matchId: matchId,
        playerNames: playerNames,
        random: random,
      );

      _controller.session = createdSession;

      _matchStatus = createdSession.match.status;
      _clock.showSaved();
      _syncClock();
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في بدء المباراة، جرّب تاني.');
    } finally {
      _setLoading(false);
    }
  }
  // ============================================================
  //
  // ============================================================

  // ============================================================
  // RESUME MATCH
  // ============================================================

  /// Restores an existing Playing Match from its saved snapshot.
  ///
  /// This method does NOT start a new match and does NOT reset
  /// the restored LudoGameEngine state.
  Future<void> resumeMatch({required String matchId}) async {
    // منع الاحتفاظ بأي اختيارات أو حركة معلقة من جلسة سابقة.
    _controller.session = null;
    _controller.clearChoices();
    _matchStatus = null;
    _isAutoMoveExecuting = false;
    _saves.reset();

    _completedPlayers.clear();

    _error = null;

    _setLoading(true);

    try {
      // الاستعادة تتم من الخدمة مباشرة، وليس من startMatch.
      final restoredSession = await service.resumeMatch(matchId: matchId);

      _controller.session = restoredSession;
      _matchStatus = restoredSession.match.status;
      _clock.showSaved();
      _syncClock();

      // The match may have been left right after a roll with only one legal
      // move; restore the automatic move so the board doesn't look frozen.
      _controller.offerAutomaticMove(_automaticMove());
    } catch (e) {
      _controller.session = null;
      _matchStatus = null;
      if (e is StateError &&
          e.toString().contains('لا توجد Snapshot محفوظة للمباراة')) {
        _error =
            'المباراة دي مينفعش تكمل: مفيش نسخة محفوظة من اللعب، '
            'لأنها بدأت قبل ما الحفظ يتضاف للتطبيق. '
            'تقدر تبدأ مباراة جديدة.';
      } else {
        _error =
            'المباراة مش راضية تكمل بسبب مشكلة في البيانات المحفوظة. '
            'المباراة وبيانات البطولة زي ما هي، ما اتمسحوش.';
      }
    } finally {
      _setLoading(false);
    }

    // The app closed after the winning move but before the result was
    // saved: the finished board was restored, so save the result now and
    // show the result screen instead of asking for the last move again.
    final restored = _session;
    if (restored != null &&
        restored.isFinished &&
        _matchStatus != MatchStatus.finished) {
      await _completeFinishedMatch();
    }
  }

  // ============================================================
  // ROLL DICE
  // ============================================================

  /// Rolls the dice through LudoGameEngine.
  ///
  /// All dice rules remain inside the Engine:
  /// - normal rolls
  /// - six
  /// - multiple sixes
  /// - third-six cancellation
  /// - no-legal-move handling
  Future<void> rollDice({bool byBot = false}) async {
    final currentSession = _session;

    if (isBotTurn != byBot) return;

    if (currentSession == null ||
        isLoading ||
        isInputLocked ||
        isSnapshotSaveBlocked ||
        isGameFinished ||
        turnState?.isRolling != true) {
      return;
    }

    try {
      _error = null;

      _isAutoMoveExecuting = false;
      _dice.clearNotice();

      // المحرك وحده مسؤول عن قواعد رمي النرد.
      final stateBeforeRoll = _controller.roll(currentSession);
      _soundDirector.rolled(stateBeforeRoll, currentSession.engine.state);
      _dice.show(stateBeforeRoll, currentSession);

      // The turn passed without a move and the length limit was reached:
      // the match ends here.
      if (currentSession.isFinished) {
        notifyListeners();
        if (_matchStatus != MatchStatus.finished) {
          await _completeFinishedMatch();
        }
        _syncClock();
        return;
      }

      // الحركة الوحيدة تتنفذ تلقائيًا، لكن بعد ما اللاعب يشوف النرد.
      final stateAfterRoll = currentSession.engine.state;
      final autoMove = _automaticMove();
      final autoDelay = _autoMoveDelayAfterRoll;

      if (autoMove != null && autoDelay == Duration.zero) {
        _controller.offerAutomaticMove(autoMove);
      }

      final saved = await _saveBoard(
        currentSession,
        'حصلت مشكلة في حفظ الرمية. دوس "إعادة المحاولة".',
      );
      if (saved && autoMove != null && autoDelay > Duration.zero) {
        await _offerAutoMoveAfterDelay(
          currentSession,
          stateAfterRoll,
          autoMove,
          autoDelay,
        );
      }
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في الرمية، جرّب تاني.');
      _controller.pendingMove = null;

      notifyListeners();
    }
  }

  /// Saves the play time counted since the last roll or move, which is
  /// otherwise saved only with the next one: called when the match is
  /// paused and when the app goes to the background (it may be closed
  /// there). Only for a time limit, and not while a roll or move is being
  /// saved (it holds the same time) or after a save failed. Never throws:
  /// a failure is shown like any failed save.
  Future<void> saveProgress() async {
    final currentSession = _session;
    if (_disposed ||
        currentSession == null ||
        currentSession.isFinished ||
        currentSession.state.limit.minutes == null ||
        isSnapshotSaveBlocked ||
        _matchStatus != MatchStatus.playing) {
      return;
    }
    try {
      await _saves.savePlayTime(currentSession);
    } catch (e) {
      if (_disposed) return;
      _error = userMessage(
        e,
        'وقت اللعب الأخير ما اتحفظش. دوس "إعادة المحاولة".',
      );
      notifyListeners();
    }
  }

  Future<void> retrySnapshotSave() async {
    final currentSession = _session;

    if (currentSession == null ||
        _leaving ||
        isSavingSnapshot ||
        !hasSnapshotSaveError) {
      return;
    }

    try {
      await _saves.retry(currentSession);
      _error = null;
      // The roll or move whose save failed may have left a single legal
      // move: offer it again, as after a save that worked. The computer
      // picks its own move.
      if (_controller.pendingMove == null && !isBotTurn) {
        _controller.offerAutomaticMove(_automaticMove());
      }
    } catch (e) {
      _error = userMessage(e, 'لسه مقدرناش نحفظ. جرّب تاني.');
    } finally {
      notifyListeners();
    }
  }

  // ===========================================================
  //  executePendingAutoMove
  //============================================================
  Future<void> executePendingAutoMove() async {
    if (_isAutoMoveExecuting ||
        isLoading ||
        isSnapshotSaveBlocked ||
        isGameFinished) {
      return;
    }

    final move = _controller.pendingMove;
    final currentSession = _session;

    if (move == null ||
        currentSession == null ||
        turnState?.isPlaying != true) {
      return;
    }

    // نتحقق أن الحركة ما زالت قانونية قبل تنفيذها.
    if (!_controller.isLegal(move)) {
      _controller.pendingMove = null;
      notifyListeners();
      return;
    }

    // قفل التنفيذ قبل أي عملية غير متزامنة.
    _isAutoMoveExecuting = true;
    _controller.pendingMove = null;

    notifyListeners();

    try {
      await executeMove(move);
    } finally {
      _isAutoMoveExecuting = false;
      notifyListeners();
    }
  }

  // ============================================================
  // SELECT TOKEN
  // ============================================================
  /// Handles a token tap using the legal moves from LudoGameEngine.
  ///
  /// One legal move  -> execute immediately.
  /// Multiple moves  -> select the token and show its move options.
  /// No legal moves  -> do not move the token.
  Future<void> handleTokenTap(LudoToken token) async {
    if (isSnapshotSaveBlocked || isInputLocked || isBotTurn || isLoading) {
      return;
    }
    if (_controller.tapToken(token)) notifyListeners();
  }

  /// UI-only token selection
  ///
  /// This method NEVER moves a token
  /// and NEVER changes the LudoGameEngine.
  void selectToken(String tokenId) {
    _controller.toggleToken(tokenId);
    notifyListeners();
  }

  void clearSelection() {
    if (selectedTokenId == null && selectedRollSequence == null) return;
    _controller.clearSelection();
    notifyListeners();
  }

  // ============================================================
  // EXECUTE MOVE
  // ============================================================

  /// Executes an already validated MoveOption through
  /// the LudoGameEngine.
  ///
  /// If the move finishes the complete Ludo game,
  /// the provider automatically persists the Match.
  Future<void> executeMove(MoveOption move) async {
    // A token can land (its animation ends) after the players chose to
    // leave. The move is not played: the board saved before it is what
    // they come back to. It is kept, held like an offered move, and played
    // if the match goes on (the cancel failed). The same when the play
    // time failed to save while the token was walking: the retry plays it.
    if (_leaving || (hasSnapshotSaveError && !isGameFinished)) {
      _controller.pendingMove = move;
      return;
    }
    if (isSnapshotSaveBlocked || isLoading || isGameFinished) {
      return;
    }

    final currentSession = _session;

    if (_isAutoMoveExecuting &&
        _controller.pendingMove != null &&
        move != _controller.pendingMove) {
      return;
    }

    if (currentSession == null) {
      _setError('مفيش مباراة شغالة دلوقتي.');
      return;
    }

    try {
      _error = null;

      // تنفيذ الحركة من خلال المحرك فقط.
      final stateBeforeMove = _controller.play(currentSession, move);
      _soundDirector.moved(stateBeforeMove, currentSession.engine.state, move);

      // لو المباراة انتهت، نحفظ النتيجة النهائية.
      // لا نحفظ Snapshot عادية لحالة منتهية.
      if (currentSession.isFinished) {
        notifyListeners();

        if (_matchStatus != MatchStatus.finished) {
          await _completeFinishedMatch();
        }

        return;
      }

      // The turn goes on (e.g. 6 then 3, the 6 was played) and the rest
      // has a single legal move: play it automatically, like after a roll.
      final stateAfterMove = currentSession.engine.state;
      final autoMove = _automaticMove();

      if (autoMove != null && autoMoveDelay == Duration.zero) {
        _controller.offerAutomaticMove(autoMove);
      }

      // حفظ الحالة الجديدة بعد الحركة (اللعب مقفول أثناء الحفظ).
      final saved = await _saveBoard(
        currentSession,
        'حصلت مشكلة في حفظ الحركة. دوس "إعادة المحاولة".',
      );

      // Not awaited: the board waits for executeMove to finish its
      // animation bookkeeping before it can start the next move.
      if (saved && autoMove != null && autoMoveDelay > Duration.zero) {
        unawaited(
          _offerAutoMoveAfterDelay(
            currentSession,
            stateAfterMove,
            autoMove,
            autoMoveDelay,
          ),
        );
      }
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في الحركة، جرّب تاني.');
      notifyListeners();
    }
  }

  // ============================================================
  // WITHDRAWAL
  // ============================================================

  /// People (not computer players) who may withdraw now: still playing,
  /// neither finished nor already withdrawn.
  List<LudoPlayer> get withdrawablePlayers => _controller.withdrawablePlayers;

  /// [playerId] withdraws from this match (decision 08, 2026-12-02): last
  /// place with that place's normal points, tokens off the board, turns
  /// skipped. Saved like a move; when it ends the match (enough players
  /// finished, or only computer players left) the result is saved.
  ///
  /// Returns false when it could not be done now (an animation or a save
  /// is running, or the player cannot withdraw).
  Future<bool> withdrawPlayer(String playerId) async {
    if (isSnapshotSaveBlocked ||
        isLoading ||
        isGameFinished ||
        isInputLocked ||
        _isAutoMoveExecuting) {
      return false;
    }

    final currentSession = _session;
    if (currentSession == null ||
        !currentSession.engine.canWithdraw(playerId)) {
      return false;
    }

    try {
      _error = null;
      _controller.withdraw(currentSession, playerId);

      if (currentSession.isFinished) {
        notifyListeners();
        if (_matchStatus != MatchStatus.finished) {
          await _completeFinishedMatch();
        }
        return true;
      }

      await _saveBoard(
        currentSession,
        'حصلت مشكلة في حفظ الانسحاب. دوس "إعادة المحاولة".',
      );
      return true;
    } catch (e) {
      _error = userMessage(e, 'اللاعب ده ما ينفعش ينسحب دلوقتي.');
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // HANDLE ROLL TAP
  // ============================================================
  Future<void> handleAvailableRollTap(int sequence) async {
    if (isBotTurn ||
        isInputLocked ||
        isLoading ||
        isSnapshotSaveBlocked ||
        isGameFinished) {
      return;
    }
    if (_controller.tapRoll(sequence)) notifyListeners();
  }

  // ============================================================
  // COMPLETE FINISHED MATCH
  // ============================================================

  /// Internal lifecycle operation.
  ///
  /// The UI does NOT call this directly.
  Future<void> _completeFinishedMatch() async {
    final currentSession = _session;

    if (currentSession == null) {
      _setError('مفيش مباراة شغالة دلوقتي.');
      return;
    }

    if (!currentSession.isFinished) {
      _setError('محرك اللعبة لم ينتهِ بعد.');
      return;
    }

    if (_matchStatus == MatchStatus.finished) {
      return;
    }

    _setLoading(true);
    _error = null;

    try {
      // Tracked like every save, so leaving, a WAL checkpoint and an export
      // wait for the result.
      final updatedPlayers = await _saves.track(
        () => service.completeMatch(currentSession),
      );

      _completedPlayers
        ..clear()
        ..addAll(updatedPlayers);

      _matchStatus = MatchStatus.finished;
      _syncClock();
    } catch (e) {
      _error = userMessage(
        e,
        'حصلت مشكلة في حفظ نتيجة المباراة. دوس «إعادة حفظ النتيجة» '
        'قبل ما تخرج، عشان آخر حركة ما تضيعش.',
      );
    } finally {
      _setLoading(false);
    }
  }

  // ============================================================
  // RETRY FINAL PERSISTENCE
  // ============================================================

  /// Used only when the Ludo engine already finished
  /// but persistence failed.
  ///
  /// This is NOT the normal match-completion flow.
  Future<void> retryFinishPersistence() async {
    final currentSession = _session;

    if (currentSession == null) {
      _setError('مفيش مباراة شغالة دلوقتي.');
      return;
    }

    if (!currentSession.isFinished) {
      _setError('النتيجة بتتحفظ بعد ما اللعبة تخلص.');
      return;
    }

    if (_matchStatus == MatchStatus.finished) {
      return;
    }

    await _completeFinishedMatch();
  }

  // ============================================================
  // RESET
  // ============================================================

  /// Clears runtime/UI state.
  ///
  /// Does NOT delete the Match from the database.
  void reset() {
    _controller.session = null;
    _controller.clearChoices();
    _matchStatus = null;
    _completedPlayers.clear();
    _error = null;
    _isLoading = false;
    _leaving = false;
    _isAutoMoveExecuting = false;
    _saves.reset();
    _dice.stopRoll();
    _boardAnimating = false;

    notifyListeners();
  }

  // ============================================================
  // ERROR
  // ============================================================

  void clearError() {
    if (_error == null) {
      return;
    }

    _error = null;

    notifyListeners();
  }

  // ============================================================
  // INTERNAL HELPERS
  // ============================================================

  void _setLoading(bool value) {
    _isLoading = value;

    notifyListeners();
  }

  void _setError(String message) {
    _error = message;

    notifyListeners();
  }

  /// Offers [move] as the automatic move after [autoMoveDelay], so the
  /// players see the dice/board first. Skipped if the page closed, the
  /// state changed, or the player already moved by hand.
  Future<void> _offerAutoMoveAfterDelay(
    MatchGameSession session,
    LudoGameState expectedState,
    MoveOption move,
    Duration delay,
  ) async {
    await Future<void>.delayed(delay);
    if (!_disposed &&
        identical(_session, session) &&
        samePosition(session.engine.state, expectedState) &&
        _controller.pendingMove == null &&
        !isSnapshotSaveBlocked) {
      _controller.offerAutomaticMove(move);
      notifyListeners();
    }
  }

  /// Saves the board after a roll, move or withdrawal. True when it was
  /// saved; a failure shows [failedMessage] and play stays locked until
  /// [retrySnapshotSave] works.
  Future<bool> _saveBoard(
    MatchGameSession session,
    String failedMessage,
  ) async {
    try {
      await _saves.saveBoard(session);
      _error = null;
      return true;
    } catch (e) {
      _error = userMessage(e, failedMessage);
      return false;
    } finally {
      notifyListeners();
    }
  }
}
