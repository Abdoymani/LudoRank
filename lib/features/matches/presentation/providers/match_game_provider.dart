import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/matches/presentation/providers/roll_events.dart';

export 'package:ludo_rank/features/matches/presentation/providers/roll_events.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/database/database_checkpointer.dart';
import 'package:ludo_rank/features/matches/presentation/providers/game_sound_events.dart';

import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/available_rolls.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/dice_roll.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/game_result.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';

import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';

import '../../domain/entities/match.dart';
import '../../domain/entities/match_status.dart';
import '../../domain/services/match_game_service.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
import '../../domain/services/match_game_session.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';

class MatchGameProvider extends ChangeNotifier {
  final MatchGameService service;

  /// Plays game sound effects. Null in tests (silent).
  final GameSoundPlayer? sounds;

  MatchGameSession? _session;

  MatchStatus? _matchStatus;

  final List<MatchPlayer> _completedPlayers = [];

  String? _selectedTokenId;
  int? _selectedRollSequence;

  // الحركة الوحيدة المنتظرة للتنفيذ التلقائي.
  MoveOption? _pendingAutoMove;

  // حماية من استدعاء التنفيذ التلقائي أكثر من مرة.
  bool _isAutoMoveExecuting = false;
  bool _isLoading = false;

  String? _error;
  bool _isSavingSnapshot = false;
  bool _snapshotSaveFailed = false;

  /// Pause between showing a roll and auto-moving the only legal token,
  /// so players can see the die before the piece starts walking.
  final Duration autoMoveDelay;

  /// How long the die tumbles on the roller's card. The provider owns this
  /// timing: input waits for it, and the automatic move after a roll waits
  /// at least this long ([autoMoveDelay] is raised to it). Zero turns the
  /// animation off. Saving is never delayed by it.
  final Duration diceAnimationDuration;

  bool _disposed = false;

  // Cache of engine.getValidMoves() for the current engine state. The engine
  // replaces its state object on every change, so identity is a safe key.
  LudoGameState? _movesCacheState;
  List<MoveOption> _movesCache = const <MoveOption>[];

  /// Waits for this match's in-flight save before a WAL checkpoint.
  final DatabaseCheckpointer? checkpointer;

  MatchGameProvider({
    required this.service,
    this.sounds,
    this.autoMoveDelay = Duration.zero,
    this.diceAnimationDuration = Duration.zero,
    this.checkpointer,
  }) {
    checkpointer?.addPendingSaveWaiter(waitForPendingSave);
  }

  bool get isDisposed => _disposed;

  // Shows a roll whose turn passed without a move (no legal move or a
  // third six), which the engine otherwise skips in the same frame.
  RollNotice? _rollNotice;
  Timer? _rollNoticeTimer;
  final List<Timer> _soundTimers = <Timer>[];

  // The save started by the last roll or move; leaving the page waits for it.
  Future<void>? _pendingSave;

  RollNotice? get rollNotice => _rollNotice;

  // The roll whose die is still tumbling, shown on the roller's card even
  // when the turn already passed to the next player.
  DiceRollAnimation? _diceRoll;
  Timer? _diceTimer;
  int _diceRollCount = 0;

  /// The roll being animated, or null.
  DiceRollAnimation? get diceRoll => _diceRoll;

  bool get isDiceRolling => _diceRoll != null;

  // The board is animating a move or a captured token going home.
  bool _boardAnimating = false;

  bool get isBoardAnimating => _boardAnimating;

  /// True while an animation must finish before the next tap or roll, and
  /// once the players chose to leave.
  bool get isInputLocked => _diceRoll != null || _boardAnimating || _leaving;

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

  /// Display time for [rollNotice].
  static const Duration rollNoticeDuration = Duration(milliseconds: 1400);

  /// Waits for an in-flight snapshot save (used before leaving the match).
  Future<void> waitForPendingSave() async {
    final save = _pendingSave;
    if (save == null) return;
    try {
      await save;
    } catch (_) {
      // The save error is already shown through [error].
    }
  }

  @override
  void notifyListeners() {
    // Async saves can finish after the page closed; never touch a disposed
    // notifier.
    if (_disposed) return;
    super.notifyListeners();
    _scheduleBot();
  }

  // ============================================================
  // COMPUTER PLAYERS
  // ============================================================

  /// The computer player's brain (tests can pass a weaker or faster one).
  LudoBot bot = const LudoBot();

  /// How long the computer "thinks" before each roll and each move, so
  /// people can follow it.
  Duration botDelay = const Duration(milliseconds: 750);

  Timer? _botTimer;

  /// It is a computer player's turn (it rolls and moves on its own).
  bool get isBotTurn {
    final player = currentPlayer;
    return player != null && player.isBot && !isGameFinished;
  }

  void _scheduleBot() {
    if (_botTimer != null || !_botMayAct) return;
    final session = _session;
    final expected = session?.state;
    _botTimer = Timer(botDelay, () {
      _botTimer = null;
      if (!_botMayAct ||
          !identical(_session, session) ||
          !_samePosition(session!.state, expected!)) {
        _scheduleBot();
        return;
      }
      if (turnState?.isRolling == true) {
        unawaited(rollDice(byBot: true));
      } else if (turnState?.isPlaying == true && availableMoves.isNotEmpty) {
        MoveOption move;
        try {
          move = bot.chooseMove(session.state);
        } catch (e) {
          // Never leave the match stuck on the computer's turn: play the
          // first legal move instead.
          debugPrint('Bot move failed, playing the first legal move: $e');
          move = availableMoves.first;
        }
        _pendingAutoMove = move;
        notifyListeners();
      }
    });
  }

  bool get _botMayAct =>
      !_disposed &&
      _clockWanted &&
      isBotTurn &&
      _session != null &&
      !isLoading &&
      !isInputLocked &&
      !isSnapshotSaveBlocked &&
      _pendingAutoMove == null &&
      !_isAutoMoveExecuting;

  // ============================================================
  // LENGTH LIMIT CLOCK
  // ============================================================

  Timer? _clock;
  bool _clockWanted = false;

  /// Seconds of play counted toward a time limit, for the limit chip
  /// (updated every second without rebuilding the whole screen).
  final ValueNotifier<int> playSeconds = ValueNotifier<int>(0);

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
  /// background, pause sheet open). Time counts only while it runs.
  void setClockRunning(bool running) {
    final changed = _clockWanted != running;
    _clockWanted = running;
    // The board holds an offered automatic move while the match does not
    // run, and plays it when it runs again.
    if (changed && _pendingAutoMove != null) notifyListeners();
    _syncClock();
    // The computer waits while the match is hidden (leave sheet, app in
    // the background) and goes on when it is back.
    if (!running) {
      _botTimer?.cancel();
      _botTimer = null;
    } else {
      _scheduleBot();
    }
  }

  void _syncClock() {
    final session = _session;
    final shouldRun =
        _clockWanted &&
        !_disposed &&
        session != null &&
        session.state.limit.minutes != null &&
        !session.isFinished;
    if (shouldRun && _clock == null) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } else if (!shouldRun && _clock != null) {
      _clock!.cancel();
      _clock = null;
    }
  }

  void _tick() {
    final session = _session;
    if (session == null || session.isFinished) {
      _syncClock();
      return;
    }
    // A failed save blocks play until it is retried: that time is nobody's
    // turn, so it does not count (decision 08, 2026-12-17).
    if (_snapshotSaveFailed) return;
    final wasReached = session.state.limitReached;
    session.engine.addPlayTime(1);
    playSeconds.value = session.state.record.playSeconds;
    // The last turn starts: show it once.
    if (!wasReached && session.state.limitReached) notifyListeners();
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _botTimer = null;
    _clock?.cancel();
    _clock = null;
    playSeconds.dispose();
    _disposed = true;
    checkpointer?.removePendingSaveWaiter(waitForPendingSave);
    _rollNoticeTimer?.cancel();
    _diceTimer?.cancel();
    for (final timer in _soundTimers) {
      timer.cancel();
    }
    _soundTimers.clear();
    super.dispose();
  }

  // ============================================================
  // CONSTRUCTOR AND DESTRUCTOR isAutoMove
  // ======================================
  MoveOption? get pendingAutoMove => _pendingAutoMove;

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

  AvailableRolls get availableRolls {
    return _session?.engine.state.turnState.availableRolls ??
        const AvailableRolls();
  }

  List<MoveOption> get availableMoves {
    final session = _session;
    if (session == null) return const <MoveOption>[];

    final engineState = session.engine.state;
    final cached = _movesCacheState;
    // The play clock replaces the state every second without touching the
    // board or the turn: keep the same list then.
    final sameBoard =
        cached != null &&
        identical(cached.players, engineState.players) &&
        identical(cached.turnState, engineState.turnState) &&
        cached.currentPlayerIndex == engineState.currentPlayerIndex &&
        cached.isFinished == engineState.isFinished;
    if (sameBoard) {
      _movesCacheState = engineState;
    } else if (!identical(engineState, cached)) {
      _movesCacheState = engineState;
      _movesCache = List<MoveOption>.unmodifiable(
        session.engine.getValidMoves(),
      );
    }
    return _movesCache;
  }

  // ===========================
  /// Legal destinations for the currently selected token.
  /// Each destination keeps the original MoveOption objects.
  /// =============================
  Map<Position, List<MoveOption>> get selectedMoveDestinations {
    final session = _session;
    final tokenId = _selectedTokenId;

    if (session == null || tokenId == null) {
      return const <Position, List<MoveOption>>{};
    }

    // Same engine state and same selection: the same map, so the board's
    // selector sees no change.
    final moves = availableMoves;
    if (identical(_destinationsCacheMoves, moves) &&
        _destinationsCacheTokenId == tokenId) {
      return _destinationsCache;
    }
    _destinationsCacheMoves = moves;
    _destinationsCacheTokenId = tokenId;
    return _destinationsCache = _computeDestinations(session, tokenId);
  }

  List<MoveOption>? _destinationsCacheMoves;
  String? _destinationsCacheTokenId;
  Map<Position, List<MoveOption>> _destinationsCache =
      const <Position, List<MoveOption>>{};

  Map<Position, List<MoveOption>> _computeDestinations(
    MatchGameSession session,
    String tokenId,
  ) {
    final result = <Position, List<MoveOption>>{};

    for (final move in availableMoves) {
      final moveTokenId = switch (move) {
        MoveToken(:final tokenId) => tokenId,
        ExitToken(:final tokenId) => tokenId,
      };

      if (moveTokenId != tokenId) continue;

      final destination = session.engine.getMoveDestination(move);
      if (destination == null) continue;

      result.putIfAbsent(destination, () => <MoveOption>[]).add(move);
    }

    return Map.unmodifiable({
      for (final entry in result.entries)
        entry.key: List<MoveOption>.unmodifiable(entry.value),
    });
  }

  /// Gets the visible dice value for a legal move without exposing its sequence.
  int? rollValueForMove(MoveOption move) {
    return availableRolls.getBySequence(move.rollSequence)?.value;
  }

  /// Executes the exact legal option selected on the board.
  Future<void> handleBoardMoveTap(MoveOption move) async {
    if (isBotTurn) return;
    if (!availableMoves.any((candidate) {
      if (candidate is MoveToken && move is MoveToken) {
        return candidate.tokenId == move.tokenId &&
            candidate.steps == move.steps &&
            candidate.rollSequence == move.rollSequence;
      }

      if (candidate is ExitToken && move is ExitToken) {
        return candidate.tokenId == move.tokenId &&
            candidate.rollSequence == move.rollSequence;
      }

      return false;
    })) {
      return;
    }

    await executeMove(move);
  }

  // ===========================================================
  // وأضف Getters في قسم UI STATE:
  // ===========================================================
  bool get isSavingSnapshot => _isSavingSnapshot;

  bool get hasSnapshotSaveError => _snapshotSaveFailed;

  /// The match is on screen with nothing over it (see [setClockRunning]).
  /// The page holds an offered automatic move while it is not.
  bool get isRunning => _clockWanted;

  // The failed save was only the play time of [saveProgress]: the board of
  // the last roll or move is saved.
  bool _onlyPlayTimeUnsaved = false;

  /// True when the failed save held only the play time, not a new board.
  bool get onlyPlayTimeUnsaved => _snapshotSaveFailed && _onlyPlayTimeUnsaved;

  bool get isSnapshotSaveBlocked => _isSavingSnapshot || _snapshotSaveFailed;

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

  String? get selectedTokenId => _selectedTokenId;
  int? get selectedRollSequence => _selectedRollSequence;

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
  AvailableRolls get selectableRolls {
    final legalSequences = availableMoves
        .where((move) {
          if (_selectedTokenId == null) return true;

          if (move is MoveToken) {
            return move.tokenId == _selectedTokenId;
          }

          if (move is ExitToken) {
            return move.tokenId == _selectedTokenId;
          }

          return false;
        })
        .map((move) => move.rollSequence)
        .toSet();

    final legal = availableRolls.rolls
        .where((roll) => legalSequences.contains(roll.sequence))
        .toList(growable: false);
    if (_selectedTokenId == null) return AvailableRolls(rolls: legal);

    // For a selected token two dice of the same value are the same move:
    // one chip per value (6, 6, 4 -> 6, 4). The chip is the die already
    // chosen on the card if it has that value, else the first one.
    final selected = _selectedRollSequence;
    final keep = <int, DiceRoll>{};
    for (final roll in legal) {
      final current = keep[roll.value];
      if (current == null || roll.sequence == selected) {
        keep[roll.value] = roll;
      }
    }
    return AvailableRolls(
      rolls: legal
          .where((roll) => identical(keep[roll.value], roll))
          .toList(growable: false),
    );
  }

  /// True when every move in [moves] uses a die of the same value. For one
  /// token such moves are identical (same path, same square, same
  /// captures), whichever of the equal dice is used.
  bool _allSameValue(List<MoveOption> moves) {
    if (moves.isEmpty) return false;
    final values = moves.map(rollValueForMove).toSet();
    return values.length == 1 && values.single != null;
  }

  /// The move that uses the earliest die (lowest roll sequence).
  MoveOption _lowestSequence(List<MoveOption> moves) {
    return moves.reduce((a, b) => a.rollSequence <= b.rollSequence ? a : b);
  }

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

    _selectedTokenId = null;
    _selectedRollSequence = null;
    _isSavingSnapshot = false;
    _snapshotSaveFailed = false;

    _completedPlayers.clear();

    try {
      final createdSession = await service.startMatch(
        matchId: matchId,
        playerNames: playerNames,
        random: random,
      );

      _session = createdSession;

      _matchStatus = createdSession.match.status;
      playSeconds.value = createdSession.state.record.playSeconds;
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
    _session = null;
    _matchStatus = null;

    _selectedTokenId = null;
    _selectedRollSequence = null;

    _pendingAutoMove = null;
    _isAutoMoveExecuting = false;

    _isSavingSnapshot = false;
    _snapshotSaveFailed = false;

    _completedPlayers.clear();

    _error = null;

    _setLoading(true);

    try {
      // الاستعادة تتم من الخدمة مباشرة، وليس من startMatch.
      final restoredSession = await service.resumeMatch(matchId: matchId);

      _session = restoredSession;
      _matchStatus = restoredSession.match.status;
      playSeconds.value = restoredSession.state.record.playSeconds;
      _syncClock();

      // The match may have been left right after a roll with only one legal
      // move; restore the automatic move so the board doesn't look frozen.
      if (turnState?.isPlaying == true) {
        _pendingAutoMove = restoredSession.engine.automaticMove();
      }
    } catch (e) {
      _session = null;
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

      _selectedTokenId = null;
      _selectedRollSequence = null;
      _pendingAutoMove = null;
      _isAutoMoveExecuting = false;

      _rollNotice = null;
      _rollNoticeTimer?.cancel();

      // المحرك وحده مسؤول عن قواعد رمي النرد.
      final stateBeforeRoll = currentSession.engine.state;
      currentSession.engine.rollDice();
      _playSounds(
        GameSoundEvents.forRoll(stateBeforeRoll, currentSession.engine.state),
      );
      _startDiceAnimation(stateBeforeRoll, currentSession);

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
      final autoMove = turnState?.isPlaying == true
          ? currentSession.engine.automaticMove()
          : null;
      final autoDelay = _autoMoveDelayAfterRoll;

      if (autoMove != null && autoDelay == Duration.zero) {
        _pendingAutoMove = autoMove;
      }

      // قفل اللعب قبل بدء الحفظ.
      _isSavingSnapshot = true;
      _snapshotSaveFailed = false;

      notifyListeners();

      try {
        await _trackSave(() => service.saveSnapshot(session: currentSession));

        _isSavingSnapshot = false;
        _snapshotSaveFailed = false;

        notifyListeners();

        if (autoMove != null && autoDelay > Duration.zero) {
          await _offerAutoMoveAfterDelay(
            currentSession,
            stateAfterRoll,
            autoMove,
            autoDelay,
          );
        }
      } catch (e) {
        _isSavingSnapshot = false;
        _snapshotSaveFailed = true;
        _onlyPlayTimeUnsaved = false;

        _error = userMessage(
          e,
          'حصلت مشكلة في حفظ الرمية. دوس "إعادة المحاولة".',
        );

        notifyListeners();
      }
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في الرمية، جرّب تاني.');
      _pendingAutoMove = null;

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
        _isSavingSnapshot ||
        _snapshotSaveFailed ||
        _matchStatus != MatchStatus.playing) {
      return;
    }
    final save = _trackSave(
      () => service.saveSnapshot(session: currentSession),
    );
    try {
      await save;
    } catch (e) {
      // A roll or move saved after this one holds the same play time and a
      // newer board: its result counts, not this older failure.
      if (_disposed || !identical(_pendingSave, save)) return;
      _snapshotSaveFailed = true;
      _onlyPlayTimeUnsaved = true;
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
        _isSavingSnapshot ||
        !_snapshotSaveFailed) {
      return;
    }

    _isSavingSnapshot = true;

    notifyListeners();

    try {
      // Tracked like every save, so leaving the match, a WAL checkpoint and
      // an export wait for it.
      await _trackSave(() => service.saveSnapshot(session: currentSession));

      _snapshotSaveFailed = false;
      _error = null;
      // The roll or move whose save failed may have left a single legal
      // move: offer it again, as after a save that worked. The computer
      // picks its own move.
      if (turnState?.isPlaying == true &&
          _pendingAutoMove == null &&
          !isBotTurn) {
        _pendingAutoMove = currentSession.engine.automaticMove();
      }
    } catch (e) {
      _snapshotSaveFailed = true;
      _error = userMessage(e, 'لسه مقدرناش نحفظ. جرّب تاني.');
    } finally {
      _isSavingSnapshot = false;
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

    final move = _pendingAutoMove;
    final currentSession = _session;

    if (move == null ||
        currentSession == null ||
        turnState?.isPlaying != true) {
      return;
    }

    // نتحقق أن الحركة ما زالت قانونية قبل تنفيذها.
    final isStillLegal = availableMoves.any((candidate) {
      if (candidate is MoveToken && move is MoveToken) {
        return candidate.tokenId == move.tokenId &&
            candidate.steps == move.steps &&
            candidate.rollSequence == move.rollSequence;
      }

      if (candidate is ExitToken && move is ExitToken) {
        return candidate.tokenId == move.tokenId &&
            candidate.rollSequence == move.rollSequence;
      }

      return false;
    });

    if (!isStillLegal) {
      _pendingAutoMove = null;
      notifyListeners();
      return;
    }

    // قفل التنفيذ قبل أي عملية غير متزامنة.
    _isAutoMoveExecuting = true;
    _pendingAutoMove = null;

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
    if (isSnapshotSaveBlocked || isInputLocked || isBotTurn) {
      return;
    }
    final currentSession = _session;
    final activePlayer = currentPlayer;

    if (currentSession == null ||
        activePlayer == null ||
        token.playerId != activePlayer.playerId ||
        turnState?.isPlaying != true ||
        isLoading ||
        currentSession.isFinished) {
      return;
    }

    final tokenMoves = availableMoves
        .where((move) {
          if (move is MoveToken) return move.tokenId == token.id;
          if (move is ExitToken) return move.tokenId == token.id;
          return false;
        })
        .toList(growable: false);

    if (tokenMoves.isEmpty) return;

    // إذا اختير النرد أولًا، نحاول تنفيذ الحركة المطابقة له فقط.
    if (_selectedRollSequence != null) {
      final matchingMoves = tokenMoves
          .where((move) => move.rollSequence == _selectedRollSequence)
          .toList(growable: false);

      if (matchingMoves.length == 1) {
        _pendingAutoMove = matchingMoves.single;
        notifyListeners();
        return;
      }

      if (matchingMoves.isNotEmpty) {
        _selectedTokenId = token.id;
        notifyListeners();
        return;
      }

      // الرمية المختارة لا تناسب هذا التوكن.
      // نحدد التوكن ونترك الواجهة تعرض رمياته القانونية.
      _selectedTokenId = token.id;
      _selectedRollSequence = null;
      notifyListeners();
      return;
    }

    // لمسة واحدة تكفي عندما توجد حركة قانونية واحدة فقط، أو عندما كل
    // حركات الحجر بنفس قيمة النرد (6 و6 مثلًا): هي نفس الحركة بالظبط،
    // فمفيش داعي نسأل اللاعب يختار بين 6 و6.
    if (tokenMoves.length == 1 || _allSameValue(tokenMoves)) {
      _pendingAutoMove = _lowestSequence(tokenMoves);
      notifyListeners();
      return;
    }

    // تعدد الحركات: نحدد التوكن ليختار اللاعب النرد المناسب.
    _selectedTokenId = token.id;
    notifyListeners();
  }

  //
  /// UI-only token selection
  ///
  /// This method NEVER moves a token
  /// and NEVER changes the LudoGameEngine.
  void selectToken(String tokenId) {
    if (_selectedTokenId == tokenId) {
      _selectedTokenId = null;
      _selectedRollSequence = null;
    } else {
      _selectedTokenId = tokenId;
    }

    notifyListeners();
  }

  void clearSelection() {
    if (_selectedTokenId == null && _selectedRollSequence == null) {
      return;
    }

    _selectedTokenId = null;
    _selectedRollSequence = null;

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
      _pendingAutoMove = move;
      return;
    }
    if (isSnapshotSaveBlocked || isLoading || isGameFinished) {
      return;
    }

    final currentSession = _session;

    if (_isAutoMoveExecuting &&
        _pendingAutoMove != null &&
        move != _pendingAutoMove) {
      return;
    }

    if (currentSession == null) {
      _setError('مفيش مباراة شغالة دلوقتي.');
      return;
    }

    try {
      _error = null;

      // 1. تنفيذ الحركة من خلال المحرك فقط.
      final stateBeforeMove = currentSession.engine.state;
      currentSession.engine.executeMove(move);
      final moveSound = GameSoundEvents.forMove(
        stateBeforeMove,
        currentSession.engine.state,
        move,
      );
      if (moveSound != null) sounds?.play(moveSound);
      final haptic = GameSoundEvents.hapticFor(moveSound);
      if (haptic != null) sounds?.haptic(haptic);

      // 2. مسح اختيارات اللاعب والحركة المعلقة.
      _selectedTokenId = null;
      _selectedRollSequence = null;
      _pendingAutoMove = null;

      // 3. لو المباراة انتهت، نحفظ النتيجة النهائية.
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
      final autoMove = turnState?.isPlaying == true
          ? currentSession.engine.automaticMove()
          : null;

      if (autoMove != null && autoMoveDelay == Duration.zero) {
        _pendingAutoMove = autoMove;
      }

      // 4. قفل اللعب أثناء حفظ Snapshot.
      _isSavingSnapshot = true;
      _snapshotSaveFailed = false;

      notifyListeners();

      // 5. حفظ الحالة الجديدة بعد الحركة.
      var saved = false;
      try {
        await _trackSave(() => service.saveSnapshot(session: currentSession));

        _isSavingSnapshot = false;
        _snapshotSaveFailed = false;
        _error = null;
        saved = true;
      } catch (e) {
        _isSavingSnapshot = false;
        _snapshotSaveFailed = true;
        _onlyPlayTimeUnsaved = false;
        _error = userMessage(
          e,
          'حصلت مشكلة في حفظ الحركة. دوس "إعادة المحاولة".',
        );
      }

      notifyListeners();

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
  List<LudoPlayer> get withdrawablePlayers {
    final session = _session;
    if (session == null || session.isFinished) return const [];
    return [
      for (final player in session.state.players)
        // canWithdraw already leaves computer players out.
        if (session.engine.canWithdraw(player.playerId)) player,
    ];
  }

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
      final wasTheirTurn = currentSession.currentPlayerId == playerId;
      currentSession.engine.withdraw(playerId);

      // Another player's choices and offered move stay as they were.
      if (wasTheirTurn || currentSession.isFinished) {
        _selectedTokenId = null;
        _selectedRollSequence = null;
        _pendingAutoMove = null;
      }

      if (currentSession.isFinished) {
        notifyListeners();
        if (_matchStatus != MatchStatus.finished) {
          await _completeFinishedMatch();
        }
        return true;
      }

      _isSavingSnapshot = true;
      _snapshotSaveFailed = false;
      notifyListeners();

      try {
        await _trackSave(() => service.saveSnapshot(session: currentSession));
        _isSavingSnapshot = false;
        _snapshotSaveFailed = false;
      } catch (e) {
        _isSavingSnapshot = false;
        _snapshotSaveFailed = true;
        _onlyPlayTimeUnsaved = false;
        _error = userMessage(
          e,
          'حصلت مشكلة في حفظ الانسحاب. دوس "إعادة المحاولة".',
        );
      }

      notifyListeners();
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
        turnState?.isPlaying != true ||
        isInputLocked ||
        isLoading ||
        isSnapshotSaveBlocked ||
        isGameFinished ||
        !availableRolls.containsSequence(sequence)) {
      return;
    }

    final options = availableMoves
        .where((move) {
          if (move.rollSequence != sequence) return false;

          if (_selectedTokenId == null) return true;

          if (move is MoveToken) {
            return move.tokenId == _selectedTokenId;
          }

          if (move is ExitToken) {
            return move.tokenId == _selectedTokenId;
          }

          return false;
        })
        .toList(growable: false);

    if (options.isEmpty) return;

    // عند تحديد توكن، اختيار النرد ينفذ الحركة القانونية المرتبطة به.
    if (_selectedTokenId != null && options.length == 1) {
      _pendingAutoMove = options.single;
      notifyListeners();
      return;
    }

    // قبل تحديد التوكن، نحتفظ باختيار النرد حتى يختار اللاعب حجرًا.
    _selectedRollSequence = sequence;
    notifyListeners();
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
      final updatedPlayers = await _trackSave(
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
        'حصلت مشكلة في حفظ نتيجة المباراة. دوس زرار إعادة الحفظ فوق '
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
    _session = null;

    _matchStatus = null;

    _completedPlayers.clear();

    _selectedTokenId = null;

    _selectedRollSequence = null;

    _error = null;

    _isLoading = false;
    _leaving = false;
    _pendingAutoMove = null;
    _isAutoMoveExecuting = false;

    _isSavingSnapshot = false;
    _snapshotSaveFailed = false;

    _diceTimer?.cancel();
    _diceRoll = null;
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

  void _playSounds(List<GameSound> list) {
    final player = sounds;
    if (player == null) return;
    // Follow-up sounds (six, cancelled) wait for the dice rattle to end.
    for (var i = 0; i < list.length; i++) {
      final sound = list[i];
      if (i == 0) {
        player.play(sound);
      } else {
        late final Timer timer;
        timer = Timer(Duration(milliseconds: 420 * i), () {
          _soundTimers.remove(timer);
          if (!_disposed) player.play(sound);
        });
        _soundTimers.add(timer);
      }
    }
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
        _samePosition(session.engine.state, expectedState) &&
        _pendingAutoMove == null &&
        !isSnapshotSaveBlocked) {
      _pendingAutoMove = move;
      notifyListeners();
    }
  }

  /// Same board and turn. The play clock of a time limit changes the
  /// state every second, and that alone must not cancel the automatic move.
  static bool _samePosition(LudoGameState a, LudoGameState b) =>
      identical(a, b) ||
      (a.turnState == b.turnState &&
          listEquals(a.players, b.players) &&
          a.currentPlayerIndex == b.currentPlayerIndex &&
          a.isFinished == b.isFinished);

  /// Starts [save] once the save before it (if still running) ended, so
  /// saves land in the order they were asked for, and [_pendingSave]
  /// (what leaving waits for) ends only after all of them.
  Future<T> _trackSave<T>(Future<T> Function() save) {
    final previous = _pendingSave;
    final Future<T> next;
    if (previous == null || _savesRunning == 0) {
      next = save();
    } else {
      next = previous.then((_) {}, onError: (_) {}).then((_) => save());
    }
    _savesRunning++;
    _pendingSave = next;
    next.then((_) {}, onError: (_) {}).whenComplete(() => _savesRunning--);
    return next;
  }

  // Saves started and not ended yet.
  int _savesRunning = 0;

  /// Starts the die animation of a roll from [before] (the roller's
  /// state). A roll that passed the turn is announced when the die stops.
  void _startDiceAnimation(LudoGameState before, MatchGameSession session) {
    final value = session.engine.lastRolledValue;
    if (diceAnimationDuration == Duration.zero || value == null) {
      _showRollNoticeIfTurnPassed(before, session);
      return;
    }

    final roller = before.players[before.currentPlayerIndex];
    _diceRoll = DiceRollAnimation(
      id: ++_diceRollCount,
      playerId: roller.playerId,
      value: value,
      turnStateBefore: before.turnState,
      duration: diceAnimationDuration,
    );
    _diceTimer?.cancel();
    _diceTimer = Timer(diceAnimationDuration, () {
      if (_disposed) return;
      _diceRoll = null;
      _showRollNoticeIfTurnPassed(before, session);
      notifyListeners();
    });
  }

  void _showRollNoticeIfTurnPassed(
    LudoGameState before,
    MatchGameSession session,
  ) {
    final after = session.engine.state;
    final value = session.engine.lastRolledValue;
    if (value == null ||
        after.isFinished ||
        after.currentPlayerIndex == before.currentPlayerIndex) {
      return;
    }

    final roller = before.players[before.currentPlayerIndex];
    _rollNotice = RollNotice(
      playerId: roller.playerId,
      playerName: roller.name,
      value: value,
      turnCancelled: after.turnCancelledBySixesSince(before),
    );

    _rollNoticeTimer?.cancel();
    _rollNoticeTimer = Timer(rollNoticeDuration, () {
      if (_disposed) return;
      _rollNotice = null;
      notifyListeners();
    });
  }
}
