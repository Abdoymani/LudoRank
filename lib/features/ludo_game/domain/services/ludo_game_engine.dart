import 'dart:math';

import 'package:meta/meta.dart' show visibleForTesting;

import '../constants/ludo_paths.dart';
import '../constants/safe_cells.dart';
import '../entities/ludo_player.dart';
import '../entities/ludo_token.dart';
import '../entities/position.dart';
import '../models/available_rolls.dart';
import '../models/dice_roll.dart';
import '../models/engine_action.dart';
import '../models/game_result.dart';
import '../models/match_record.dart';
import '../models/ludo_game_state.dart';
import '../models/move_option.dart';
import '../models/turn_state.dart';
import '../rules/game_rules.dart';
import '../rules/progress_ranking.dart';
import 'capture_resolver.dart';
import 'move_generator.dart';

part 'engine/ludo_game_engine_execution.dart';
part 'engine/ludo_game_engine_turns.dart';
part 'engine/ludo_game_engine_support.dart';

/// Core domain engine for a Ludo match, played with the match's
/// [GameRules] (Fast, Classic, Two tokens, Hunter, ...).
///
/// Responsibilities:
/// - Game start
/// - Turn management
/// - Dice rolls
/// - Available rolls
/// - Move validation
/// - Token movement
/// - Safe cells
/// - Blocks
/// - Capture
/// - Home locks (captures open the home lane / the finish)
/// - Capture grants an immediate extra roll
/// - Exact finish
/// - Token-home bonus roll (when the rules give it)
/// - Player ranking
/// - Game completion
///
/// Explicitly NOT responsible for:
/// - Tournament points
/// - Withdrawal
/// - Leaderboard
/// - Persistence
/// - SQLite / Drift
/// - Provider
/// - UI
class LudoGameEngine {
  LudoGameState _state;

  final Random _random;

  /// Indicates whether the most recently executed move
  /// captured an enemy token.
  ///
  /// This flag is consumed immediately by [executeMove]
  /// to grant the capture bonus roll.
  bool _lastMoveWasCapture = false;

  /// Whether the most recently executed move earned the token-home bonus
  /// roll ([GameRules.bonusRollOnTokenHome]). Consumed like
  /// [_lastMoveWasCapture].
  bool _lastMoveEarnedHomeBonus = false;

  /// [random] is for tests (a seeded Random gives repeatable dice).
  /// The app uses the platform's cryptographic generator.
  LudoGameEngine({required LudoGameState initialState, Random? random})
    : _state = initialState,
      _random = random ?? Random.secure();

  /// The engine's behaviour version. Raise it whenever the same starting
  /// state and the same rolls and choices would play out differently (a
  /// rule change: the engine fingerprints change). A replay is exact only
  /// with the version that recorded it (docs/08_Decisions.md).
  static const int engineVersion = 1;

  /// Plays [actions] again from [initial] (a started match, or one that is
  /// started first) through the same code as a live match, and returns
  /// the state after each action, in order.
  ///
  /// Throws [StateError], naming the action's index, when an action does
  /// not fit (a move that is not legal then, a roll while a move is due,
  /// play time that is not positive or comes after the end): the actions
  /// are not from this match, or from another [engineVersion].
  static List<LudoGameState> replay({
    required LudoGameState initial,
    required Iterable<EngineAction> actions,
  }) {
    final dice = _ReplayDice();
    final engine = LudoGameEngine(initialState: initial, random: dice);
    if (!initial.isStarted) engine.startGame();

    final states = <LudoGameState>[];
    var index = 0;
    for (final action in actions) {
      switch (action) {
        case RollAction(:final value):
          if (value < 1 || value > 6) {
            throw StateError('action $index: die value $value');
          }
          if (engine.state.turnState.phase != TurnPhase.rolling) {
            throw StateError('action $index: a roll while no roll is due');
          }
          dice.next = value;
          engine.rollDice();
        case MoveAction(:final move):
          if (!engine.getValidMoves().any((m) => engine._sameMove(m, move))) {
            throw StateError('action $index: the move is not legal here');
          }
          engine.executeMove(move);
        case WithdrawAction(:final playerId):
          if (!engine.canWithdraw(playerId)) {
            throw StateError('action $index: $playerId cannot withdraw');
          }
          engine.withdraw(playerId);
        case PlayTimeAction(:final seconds):
          // A live match never records these: they would only repeat the
          // state, so they mean the actions are broken.
          if (seconds <= 0) {
            throw StateError('action $index: play time $seconds seconds');
          }
          if (engine.isFinished) {
            throw StateError('action $index: play time after the end');
          }
          engine.addPlayTime(seconds);
      }
      states.add(engine.state);
      index++;
    }
    return states;
  }

  // ============================================================
  // GETTERS
  // ============================================================

  /// Current complete game state.
  LudoGameState get state => _state;

  int? _lastRolledValue;

  /// Value of the most recent die roll. Display only: lets the UI show a
  /// roll whose turn already passed (no legal move, or a third six).
  int? get lastRolledValue => _lastRolledValue;

  /// Current player according to seat order.
  LudoPlayer get currentPlayer => _state.currentPlayer;

  /// Whether the match has started.
  bool get isStarted => _state.isStarted;

  /// Whether the match has finished.
  bool get isFinished => _state.isFinished;

  // ============================================================
  // GAME START
  // ============================================================

  /// Starts the match.
  ///
  /// Tokens #0..#(startTokensOut - 1) start on the player's own Starting
  /// Cell (Fast: token #0; Classic: none). The others stay inside Home.
  LudoGameState startGame() {
    if (_state.isStarted) {
      return _state;
    }

    if (_state.players.isEmpty) {
      throw StateError('لا يمكن بدء اللعبة بدون لاعبين.');
    }

    _state.rules.validate();

    final players = _state.players.map(_preparePlayer).toList(growable: false);

    // The starter was fixed when the state was made (seat 1 unless the
    // match chose another seat or drew one at random).
    final startingIndex = _state.startingPlayerIndex;
    if (startingIndex < 0 || startingIndex >= players.length) {
      throw StateError('اللاعب اللي بيبدأ مش موجود في المباراة.');
    }

    final firstPlayer = players[startingIndex];

    _state = _state.copyWith(
      players: players,
      currentPlayerIndex: startingIndex,
      turnState: TurnState.initial(firstPlayer.playerId),
      isStarted: true,
      isFinished: false,
      finishedPlayerIds: const [],
    );

    _lastMoveWasCapture = false;
    _lastMoveEarnedHomeBonus = false;

    return _state;
  }

  // ============================================================
  // DICE
  // ============================================================

  /// Rolls the random die.
  ///
  /// Rules:
  ///
  /// 1..5:
  /// - Roll becomes available.
  /// - Turn becomes Playing.
  ///
  /// 6:
  /// - Roll becomes available.
  /// - Turn remains Rolling.
  /// - Player gets another roll.
  ///
  /// Three sixes in a row among the unused rolls (a six already played,
  /// in a capture or any move, no longer counts):
  /// - Entire turn is cancelled.
  /// - All available rolls are discarded (moves already played stay).
  /// - Next unfinished player gets the turn.
  List<MoveOption> rollDice() {
    _ensureGameStarted();

    if (_state.isFinished) {
      return const [];
    }

    final turn = _state.turnState;

    if (turn.phase == TurnPhase.playing) {
      throw StateError('يجب تنفيذ حركة متاحة قبل رمي النرد مرة أخرى.');
    }

    if (turn.phase == TurnPhase.cancelled ||
        turn.phase == TurnPhase.completed) {
      return const [];
    }

    final sequence = turn.rolls.length + 1;
    final value = _random.nextInt(6) + 1;

    return registerDiceRoll(value: value, sequence: sequence);
  }

  // ============================================================
  // REGISTER DICE
  // ============================================================

  /// Registers a deterministic dice roll.
  ///
  /// For tests only: it accepts any value, so the app must roll through
  /// [rollDice].
  @visibleForTesting
  List<MoveOption> registerDiceRoll({
    required int value,
    required int sequence,
  }) {
    _ensureGameStarted();

    if (_state.isFinished) {
      return const [];
    }

    if (value < 1 || value > 6) {
      throw ArgumentError('قيمة النرد يجب أن تكون من 1 إلى 6.');
    }

    final turn = _state.turnState;

    if (turn.phase != TurnPhase.rolling) {
      throw StateError('لا يمكن تسجيل رمية جديدة خارج مرحلة Rolling.');
    }

    final expectedSequence = turn.rolls.length + 1;

    if (sequence != expectedSequence) {
      throw ArgumentError('تسلسل الرميات غير صحيح.');
    }

    final roll = DiceRoll(value: value, sequence: sequence);
    _lastRolledValue = value;

    final roller = _state.currentPlayer.playerId;
    _record(
      (r) => r.updateTally(
        roller,
        (t) => t.copyWith(
          rolls: t.rolls + 1,
          sixes: t.sixes + (value == 6 ? 1 : 0),
        ),
      ),
    );

    final updatedRolls = [...turn.rolls, roll];

    // ==========================================================
    // COUNT SIXES
    // ==========================================================
    //
    // sixRollCount = every six of the turn (kept for the snapshot).
    // The cancel rule only looks at the unused rolls: three sixes in a
    // row there cancel the turn. A six played earlier in the turn (in a
    // capture or any move) is gone from the hand and does not count.

    final sixRollCount = updatedRolls.where((item) => item.isSix).length;
    final hand = turn.availableRolls.add(roll);

    // ==========================================================
    // THREE SIXES IN A ROW IN THE HAND
    // ==========================================================

    if (hand.trailingSixes >= 3) {
      _record(
        (r) => r.addEvent(
          MatchEvent(
            type: MatchEventType.threeSixes,
            turn: r.turns,
            playerId: roller,
          ),
        ),
      );
      _state = _state.copyWith(
        turnState: turn.copyWith(
          rolls: updatedRolls,
          availableRolls: const AvailableRolls(),
          sixRollCount: sixRollCount,
          phase: TurnPhase.cancelled,
        ),
      );

      _cancelTurnAndMoveNext();

      return const [];
    }

    // ==========================================================
    // SIX
    // ==========================================================

    if (roll.isSix) {
      _state = _state.copyWith(
        turnState: turn.copyWith(
          rolls: updatedRolls,
          availableRolls: turn.availableRolls.add(roll),
          sixRollCount: sixRollCount,
          phase: TurnPhase.rolling,
        ),
      );

      return const [];
    }

    // ==========================================================
    // NON-SIX
    // ==========================================================

    _state = _state.copyWith(
      turnState: turn.copyWith(
        rolls: updatedRolls,
        availableRolls: turn.availableRolls.add(roll),
        sixRollCount: sixRollCount,
        phase: TurnPhase.playing,
      ),
    );

    final moves = getValidMoves();

    // No legal movement at all.
    if (moves.isEmpty) {
      _finishTurnWithoutMove();

      return const [];
    }

    return moves;
  }

  // ============================================================
  // VALID MOVES
  // ============================================================

  /// Returns every legal move available to the current player.
  ///
  /// The player may choose:
  /// - any legal token
  /// - with any available roll
  ///
  /// The engine never auto-selects a token.
  List<MoveOption> getValidMoves() => MoveGenerator(_state).validMoves();

  // ============================================================
  // AUTOMATIC MOVE
  // ============================================================

  /// Most positions explored before giving up (the player then chooses).
  static const int _automaticMoveBudget = 300;

  /// The move to play without asking, or null when the player has a real
  /// choice.
  ///
  /// Not only when there is one legal move: also when every legal move
  /// ends the turn in the same position. That covers tokens that are the
  /// same for the rules (several at home after a 6, two on one square)
  /// and one token with two rolls whose order changes nothing (6 then 3
  /// with no capture or blocked step on the way).
  MoveOption? automaticMove() {
    final moves = getValidMoves();
    if (moves.isEmpty) return null;
    if (moves.length == 1) return moves.single;

    final outcomes = <String>{};
    var budget = _automaticMoveBudget;

    // False when the search gave up or found two outcomes.
    bool explore(LudoGameState state) {
      final engine = LudoGameEngine(initialState: state, random: _random);
      final seen = <String>{};
      for (final move in engine.getValidMoves()) {
        // Moves that are the same for the rules lead to the same place.
        if (!seen.add(engine._moveKey(move))) continue;
        if (--budget < 0) return false;

        final branch = LudoGameEngine(initialState: state, random: _random)
          ..executeMove(move);
        final after = branch.state;
        final sameTurn =
            !after.isFinished &&
            after.currentPlayerIndex == state.currentPlayerIndex &&
            after.turnState.phase == TurnPhase.playing &&
            branch.getValidMoves().isNotEmpty;

        if (sameTurn) {
          if (!explore(after)) return false;
        } else {
          outcomes.add(_outcomeOf(after));
        }
        if (outcomes.length > 1) return false;
      }
      return true;
    }

    return explore(_state) && outcomes.length == 1 ? moves.first : null;
  }

  /// What makes two moves the same for the rules: the kind of move, where
  /// the token stands, and the roll's value.
  String _moveKey(MoveOption move) {
    final player = _state.currentPlayer;
    final tokenId = switch (move) {
      MoveToken(:final tokenId) => tokenId,
      ExitToken(:final tokenId) => tokenId,
    };
    final token = player.tokens.firstWhere((t) => t.id == tokenId);
    final roll = _state.turnState.availableRolls.rolls
        .firstWhere((r) => r.sequence == move.rollSequence)
        .value;
    final kind = move is ExitToken ? 'exit' : 'move';
    return '$kind:${token.state.name}:${token.positionInPath}:$roll';
  }

  /// The position at the end of a turn, with tokens of one player taken
  /// as interchangeable.
  static String _outcomeOf(LudoGameState state) {
    final buffer = StringBuffer()
      ..write(state.currentPlayerIndex)
      ..write('|${state.isFinished}|${state.turnState.phase.name}|')
      ..write(
        state.turnState.availableRolls.rolls.map((r) => r.value).join(','),
      )
      ..write('|${state.finishedPlayerIds.join(',')}');
    for (final player in state.players) {
      final tokens = [
        for (final t in player.tokens) '${t.state.name}:${t.positionInPath}',
      ]..sort();
      buffer.write('|${player.playerId}:${player.captureCount}:$tokens');
    }
    return buffer.toString();
  }

  // ============================================================
  // GET MOVE DESTINATION
  // ============================================================
  Position? getMoveDestination(MoveOption move) {
    final isLegal = getValidMoves().any(
      (candidate) => _sameMove(candidate, move),
    );
    if (!isLegal) return null;

    final tokenId = switch (move) {
      MoveToken(:final tokenId) => tokenId,
      ExitToken(:final tokenId) => tokenId,
    };

    final player = _state.currentPlayer;
    final tokenIndex = player.tokens.indexWhere((token) => token.id == tokenId);
    if (tokenIndex == -1) return null;

    final token = player.tokens[tokenIndex];
    final path = LudoPaths.forColor(player.color);

    if (move is ExitToken) {
      return token.isInitial ? path.startingPosition : null;
    }

    if (move is MoveToken) {
      final destination = MoveGenerator(_state).destinationStep(
        path: path,
        player: player,
        token: token,
        steps: move.steps,
      );
      if (destination == null) return null;

      return path.positionAt(
        step: destination.step,
        useHomeLane: destination.useHomeLane,
      );
    }

    return null;
  }

  // ============================================================
  // EXECUTE MOVE
  // ============================================================

  /// Executes a move selected by the player.
  ///
  /// The move MUST exist in [getValidMoves].
  LudoGameState executeMove(MoveOption move) {
    _ensureGameStarted();

    if (_state.isFinished) {
      throw StateError('اللعبة انتهت بالفعل.');
    }

    final validMoves = getValidMoves();

    final isValid = validMoves.any((option) => _sameMove(option, move));

    if (!isValid) {
      throw StateError('الحركة المحددة غير قانونية.');
    }

    _lastMoveWasCapture = false;
    _lastMoveEarnedHomeBonus = false;

    final mover = _state.currentPlayer.playerId;
    final homeBefore = _state.finishedTokensOf(_state.currentPlayer);

    // ==========================================================
    // EXECUTE ACTUAL MOVE
    // ==========================================================

    if (move is ExitToken) {
      _executeExitToken(move);
    } else if (move is MoveToken) {
      _executeMoveToken(move);
    } else {
      throw StateError('نوع الحركة غير مدعوم.');
    }

    // ==========================================================
    // UPDATED PLAYER
    // ==========================================================

    final updatedPlayer = _state.currentPlayer;

    if (_state.finishedTokensOf(updatedPlayer) > homeBefore) {
      _record(
        (r) => r
            .updateTally(mover, (t) => t.copyWith(tokensHome: t.tokensHome + 1))
            .addEvent(
              MatchEvent(
                type: MatchEventType.tokenHome,
                turn: r.turns,
                playerId: mover,
              ),
            ),
      );
    }

    // ==========================================================
    // PLAYER FINISH
    // ==========================================================

    final playerFinished = _hasPlayerFinished(updatedPlayer);

    if (playerFinished) {
      // اللاعب وصّل عدد القطع المطلوب (tokensToFinish).
      //
      // جميع Tokens الأخرى الخاصة بهذا اللاعب
      // تعود فورًا إلى Home.
      _resetRemainingTokensAfterPlayerFinish(updatedPlayer.playerId);

      // تسجيل Rank الحقيقي للاعب الذي وصل Finish.
      _registerPlayerFinished(updatedPlayer.playerId);
      _record(
        (r) => r.addEvent(
          MatchEvent(
            type: MatchEventType.playerFinished,
            turn: r.turns,
            playerId: mover,
          ),
        ),
      );
    }

    // ==========================================================
    // CONSUME USED ROLL
    // ==========================================================

    final updatedTurn = _consumeRoll(move.rollSequence);

    _state = _state.copyWith(turnState: updatedTurn);

    // ==========================================================
    // MATCH END
    // ==========================================================
    //
    // كل الأنماط:
    //
    // 2 players -> 1 finisher
    // 3 players -> 2 finishers
    // 4 players -> 3 finishers
    //
    // بمجرد الوصول للعدد المطلوب:
    // المباراة تنتهي فورًا.
    //
    if (_matchEndReached) {
      _state = _state.copyWith(
        isFinished: true,
        turnState: updatedTurn.copyWith(
          availableRolls: const AvailableRolls(),
          phase: TurnPhase.completed,
        ),
      );

      _lastMoveWasCapture = false;
      _lastMoveEarnedHomeBonus = false;

      return _state;
    }

    // ==========================================================
    // PLAYER FINISHED BUT MATCH CONTINUES
    // ==========================================================

    if (playerFinished) {
      _lastMoveWasCapture = false;
      _lastMoveEarnedHomeBonus = false;

      return _moveToNextPlayer();
    }

    // ==========================================================
    // CAPTURE BONUS / TOKEN-HOME BONUS
    // ==========================================================
    //
    // رمية زيادة على طول. الستات اللي لسه في الإيد بتتحسب مع الرمية
    // الجديدة، والستة اللي اتلعبت خلاص ما بتتحسبش.

    if (_lastMoveWasCapture || _lastMoveEarnedHomeBonus) {
      _state = _state.copyWith(
        turnState: updatedTurn.copyWith(phase: TurnPhase.rolling),
      );

      _lastMoveWasCapture = false;
      _lastMoveEarnedHomeBonus = false;

      return _state;
    }

    // ==========================================================
    // REMAINING ROLLS
    // ==========================================================
    //
    // وجود Roll 6 متبقية لا يعيد اللاعب إلى Rolling.
    // الرميات المتاحة تُستخدم مباشرة.
    //
    if (_state.turnState.availableRolls.isNotEmpty) {
      final remainingMoves = getValidMoves();

      if (remainingMoves.isEmpty) {
        return _finishTurnWithoutMove();
      }

      _state = _state.copyWith(
        turnState: updatedTurn.copyWith(phase: TurnPhase.playing),
      );

      return _state;
    }

    // ==========================================================
    // NO ROLLS LEFT
    // ==========================================================

    return _moveToNextPlayer();
  }

  // ============================================================
  // WITHDRAWAL
  // ============================================================

  /// Whether [playerId] may still withdraw: a person (computer players
  /// never withdraw), the match is running and they neither finished nor
  /// withdrew already.
  bool canWithdraw(String playerId) {
    final player = _state.getPlayerById(playerId);
    return player != null &&
        !player.isBot &&
        _state.isStarted &&
        !_state.isFinished &&
        !_state.isOut(playerId);
  }

  /// [playerId] leaves this match (decision 08, 2026-12-02): they take
  /// the last place still free (the first to leave is last) with that
  /// place's normal points, their tokens leave the board, and their turns
  /// are skipped. When their turn was on, it passes to the next player.
  ///
  /// The match ends at once when the players still in it are enough to
  /// end it (everyone but one finished), or when only computer players
  /// are left: those are then ranked by progress, like at the length
  /// limit.
  LudoGameState withdraw(String playerId) {
    _ensureGameStarted();
    if (!canWithdraw(playerId)) {
      throw StateError('اللاعب ده ما ينفعش ينسحب دلوقتي.');
    }

    final index = _state.players.indexWhere((p) => p.playerId == playerId);
    final player = _state.players[index];
    final players = [..._state.players];
    players[index] = player.copyWith(
      tokens: [
        for (final token in player.tokens)
          token.isFinished || token.isInitial
              ? token
              : token.copyWith(
                  position: const Position(row: 0, column: 0),
                  positionInPath: -1,
                  state: LudoTokenState.initial,
                  homeEntryPending: false,
                ),
      ],
    );
    _state = _state.copyWith(
      players: players,
      withdrawnPlayerIds: [..._state.withdrawnPlayerIds, playerId],
    );
    _record(
      (r) => r.addEvent(
        MatchEvent(
          type: MatchEventType.withdrew,
          turn: r.turns,
          playerId: playerId,
        ),
      ),
    );

    final stillPlaying = _state.players
        .where((p) => !_state.isOut(p.playerId))
        .toList();
    final onlyComputersLeft =
        stillPlaying.isNotEmpty && stillPlaying.every((p) => p.isBot);

    if (_matchEndReached || onlyComputersLeft) {
      _state = _state.copyWith(
        isFinished: true,
        turnState: _state.turnState.copyWith(
          availableRolls: const AvailableRolls(),
          phase: TurnPhase.completed,
        ),
      );
      _lastMoveWasCapture = false;
      _lastMoveEarnedHomeBonus = false;
      return _state;
    }

    if (_state.currentPlayer.playerId == playerId) {
      return _cancelTurnAndMoveNext();
    }
    return _state;
  }

  // ============================================================
  // MATCH RECORD / LENGTH LIMIT
  // ============================================================

  void _record(MatchRecord Function(MatchRecord record) update) {
    _state = _state.copyWith(record: update(_state.record));
  }

  /// Counts [seconds] more of play toward a time limit. When the limit is
  /// reached the match ends at the end of the current turn.
  void addPlayTime(int seconds) {
    if (seconds <= 0 || !_state.isStarted || _state.isFinished) return;
    _record((r) => r.copyWith(playSeconds: r.playSeconds + seconds));
  }

  /// Ends the match because the length limit was reached. Players who did
  /// not finish are ranked by progress in [getResult].
  void _endByLimit() {
    _record(
      (r) => r.addEvent(
        MatchEvent(type: MatchEventType.limitReached, turn: r.turns),
      ),
    );
    _state = _state.copyWith(
      isFinished: true,
      endedByLimit: true,
      turnState: _state.turnState.copyWith(
        availableRolls: const AvailableRolls(),
        phase: TurnPhase.completed,
      ),
    );
    _lastMoveWasCapture = false;
    _lastMoveEarnedHomeBonus = false;
  }

  /// How far [player] got: tokens home first, then (Hunter) how many home
  /// locks they have open, then the distance of their best tokens (as many
  /// as the mode needs to finish). Higher is better.
  (int, int, int) progressOf(LudoPlayer player) {
    final distances =
        player.tokens
            .map(
              (token) => token.isFinished
                  ? LudoPath.totalLength
                  : token.isInitial
                  ? 0
                  : token.positionInPath + 1,
            )
            .toList()
          ..sort((a, b) => b.compareTo(a));
    final best = distances
        .take(_state.rules.tokensToFinish)
        .fold<int>(0, (sum, d) => sum + d);
    return (
      _state.finishedTokensOf(player),
      capturesTowardLocksOf(player),
      best,
    );
  }

  /// Hunter: captures [player] holds toward the home locks (0..2). With
  /// the old two-lock rules this equals the locks open. In modes where
  /// captures are not the point (Fast) it is 0 and does not rank.
  int capturesTowardLocksOf(LudoPlayer player) {
    final rules = _state.rules;
    if (!rules.capturesMatter) return 0;
    return rules.clampCaptures(player.captureCount);
  }

  // ============================================================
  // GAME RESULT
  // ============================================================

  /// Builds the domain-level game result.
  ///
  /// Tournament points are intentionally
  /// calculated outside the engine.
  GameResult getResult() {
    final results = <GamePlayerResult>[];
    final rankedPlayerIds = <String>{};

    // ==========================================================
    // REAL FINISHERS
    // ==========================================================

    for (var index = 0; index < _state.finishedPlayerIds.length; index++) {
      final playerId = _state.finishedPlayerIds[index];

      results.add(
        GamePlayerResult(playerId: playerId, rank: index + 1, finished: true),
      );

      rankedPlayerIds.add(playerId);
    }

    // ==========================================================
    // REMAINING PLAYER
    // ==========================================================
    //
    // عندما تنتهي المباراة عند playersCount - 1:
    //
    // يوجد لاعب واحد فقط لم يصل Finish.
    //
    // هذا اللاعب يحصل تلقائيًا على آخر Rank،
    // لكن finished = false لأنه لم يصل Finish فعليًا.
    //
    if (_state.isFinished) {
      var nextRank = results.length + 1;

      final remaining = _state.players
          .where(
            (player) =>
                !rankedPlayerIds.contains(player.playerId) &&
                !_state.isWithdrawn(player.playerId),
          )
          .toList();
      // Several players left unfinished (the length limit, or only
      // computer players left after a withdrawal): ranked by progress.
      final byProgress = rankedByProgress(
        playerIds: [for (final p in _state.players) p.playerId],
        finished: rankedPlayerIds,
        withdrawn: _state.withdrawnPlayerIds.toSet(),
        endedByLimit: _state.endedByLimit,
      );
      if (byProgress.isNotEmpty) {
        remaining.sort((a, b) {
          final pa = progressOf(a);
          final pb = progressOf(b);
          if (pa.$1 != pb.$1) return pb.$1.compareTo(pa.$1);
          if (pa.$2 != pb.$2) return pb.$2.compareTo(pa.$2);
          if (pa.$3 != pb.$3) return pb.$3.compareTo(pa.$3);
          return a.seat.compareTo(b.seat);
        });
      }

      for (final player in remaining) {
        if (rankedPlayerIds.contains(player.playerId)) {
          continue;
        }

        results.add(
          GamePlayerResult(
            playerId: player.playerId,
            rank: nextRank,
            finished: false,
          ),
        );

        rankedPlayerIds.add(player.playerId);
        nextRank++;
      }

      // Withdrawn players last: the latest to leave above the earlier.
      for (final playerId in _state.withdrawnPlayerIds.reversed) {
        results.add(
          GamePlayerResult(
            playerId: playerId,
            rank: nextRank,
            finished: false,
            withdrawn: true,
          ),
        );
        nextRank++;
      }
    }

    return GameResult(players: results, isFinished: _state.isFinished);
  }

  // ============================================================
  // VALIDATION
  // ============================================================

  void _ensureGameStarted() {
    if (!_state.isStarted) {
      throw StateError('اللعبة لم تبدأ.');
    }
  }
}

/// The dice of a replay: each roll shows the value the replay sets.
class _ReplayDice implements Random {
  int? next;

  @override
  int nextInt(int max) {
    final value = next;
    if (value == null || max != 6) {
      throw StateError('replay: a roll with no recorded value');
    }
    next = null;
    return value - 1;
  }

  @override
  bool nextBool() => throw UnsupportedError('replay dice');

  @override
  double nextDouble() => throw UnsupportedError('replay dice');
}
