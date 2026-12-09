import 'dart:math';

import 'package:meta/meta.dart' show visibleForTesting;

import 'package:ludo_rank/features/players/domain/bot_players.dart';

import '../constants/ludo_paths.dart';
import '../constants/safe_cells.dart';
import '../entities/ludo_player.dart';
import '../entities/ludo_token.dart';
import '../entities/position.dart';
import '../models/available_rolls.dart';
import '../models/dice_roll.dart';
import '../models/game_result.dart';
import '../models/match_record.dart';
import '../models/ludo_game_state.dart';
import '../models/move_option.dart';
import '../models/turn_state.dart';
import '../rules/game_rules.dart';
import '../rules/progress_ranking.dart';
import 'ludo_move_tracer.dart';

/// نتيجة حساب Destination داخل المسار.
///
/// نحتاج الاثنين معًا لأن Step 51 له تفسيرين:
///
/// - Main Loop Step 51
/// - Home Lane Step 51
///
/// لذلك لا يكفي أن نرجع رقم Step فقط.
class _PathDestination {
  final int step;

  /// true  = Step محسوب على مسار Home Lane
  /// false = Step محسوب على Main Loop
  final bool useHomeLane;

  const _PathDestination({required this.step, required this.useHomeLane});
}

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
  List<MoveOption> getValidMoves() {
    final turn = _state.turnState;

    if (!_state.isStarted || _state.isFinished) {
      return const [];
    }

    if (turn.phase != TurnPhase.playing) {
      return const [];
    }

    if (turn.availableRolls.isEmpty) {
      return const [];
    }

    final player = _state.currentPlayer;

    final moves = <MoveOption>[];

    for (final roll in turn.availableRolls.rolls) {
      for (final token in player.tokens) {
        final move = _getMoveOptionForToken(
          player: player,
          token: token,
          roll: roll,
        );

        if (move != null) {
          moves.add(move);
        }
      }
    }

    return List.unmodifiable(moves);
  }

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
    final path = _pathFor(player.color);

    if (move is ExitToken) {
      return token.isInitial ? path.startingPosition : null;
    }

    if (move is MoveToken) {
      final destination = _calculateDestinationStep(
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
  // MOVE CALCULATION
  // ============================================================

  MoveOption? _getMoveOptionForToken({
    required LudoPlayer player,
    required LudoToken token,
    required DiceRoll roll,
  }) {
    // Finished token cannot move.
    if (token.isFinished) {
      return null;
    }

    // ==========================================================
    // EXIT TOKEN
    // ==========================================================

    if (token.isInitial) {
      if (!roll.isSix) {
        return null;
      }

      return ExitToken(tokenId: token.id, rollSequence: roll.sequence);
    }

    // ==========================================================
    // MOVABLE TOKEN
    // ==========================================================

    final isMovableState =
        token.state == LudoTokenState.normal ||
        token.state == LudoTokenState.safe;

    if (!isMovableState) {
      return null;
    }

    if (token.positionInPath < 0 ||
        token.positionInPath > LudoPath.finishStep) {
      return null;
    }

    final path = _pathFor(player.color);

    // ==========================================================
    // DESTINATION
    // ==========================================================

    final destination = _calculateDestinationStep(
      path: path,
      player: player,
      token: token,
      steps: roll.value,
    );

    if (destination == null) {
      return null;
    }

    final destinationPosition = path.positionAt(
      step: destination.step,
      useHomeLane: destination.useHomeLane,
    );

    // IMPORTANT:
    //
    // Do NOT use only:
    //
    // path.isHomeLaneStep(destination.step)
    //
    // because Step 51 can still be Main Loop.
    //
    final destinationIsHomeLane = destination.useHomeLane;

    if (_isBlockedDestination(
      player: player,
      destination: destinationPosition,
      isHomeLane: destinationIsHomeLane,
    )) {
      return null;
    }

    return MoveToken(
      tokenId: token.id,
      steps: roll.value,
      rollSequence: roll.sequence,
    );
  }

  // ============================================================
  // DESTINATION CALCULATION
  // ============================================================

  _PathDestination? _calculateDestinationStep({
    required LudoPath path,
    required LudoPlayer player,
    required LudoToken token,
    required int steps,
  }) {
    // المنطق كله في LudoMoveTracer عشان الأنيميشن يستخدم نفس الحساب.
    final trace = LudoMoveTracer.trace(
      path: path,
      homeLaneOpen: _state.homeLaneOpenForToken(player, token),
      finishOpen: _state.finishOpenFor(player),
      token: token,
      steps: steps,
    );

    if (trace == null || trace.isEmpty) {
      return null;
    }

    final last = trace.last;

    return _PathDestination(step: last.step, useHomeLane: last.useHomeLane);
  }

  // ============================================================
  // BLOCKS
  // ============================================================

  /// Determines whether the final destination is blocked.
  ///
  /// Rules:
  /// - Safe cells are never blocked.
  /// - Home Lane is never blocked.
  /// - 2+ own tokens = own block.
  /// - 2+ enemy tokens = enemy block.
  /// - Exactly 1 enemy token is capturable.
  /// - Blocks only affect landing, not passing over.
  bool _isBlockedDestination({
    required LudoPlayer player,
    required Position destination,
    required bool isHomeLane,
  }) {
    if (isHomeLane) {
      return false;
    }

    if (SafeCells.contains(destination)) {
      return false;
    }

    var ownCount = 0;
    var enemyCount = 0;

    for (final otherPlayer in _state.players) {
      for (final token in otherPlayer.tokens) {
        if (token.isInitial || token.isFinished) {
          continue;
        }

        if (token.position != destination) {
          continue;
        }

        if (otherPlayer.playerId == player.playerId) {
          ownCount++;
        } else {
          enemyCount++;
        }
      }
    }

    // Own block.
    if (ownCount >= 2) {
      return true;
    }

    // Enemy block.
    if (enemyCount >= 2) {
      return true;
    }

    return false;
  }

  // ============================================================
  // EXIT TOKEN
  // ============================================================

  /// Moves an Initial token onto its own Starting Cell.
  void _executeExitToken(ExitToken move) {
    final playerIndex = _state.currentPlayerIndex;

    final player = _state.players[playerIndex];

    final tokenIndex = player.tokens.indexWhere(
      (token) => token.id == move.tokenId,
    );

    if (tokenIndex == -1) {
      throw StateError('الـ Token غير موجود.');
    }

    final token = player.tokens[tokenIndex];

    if (!token.isInitial) {
      throw StateError('الـ Token ليس في الحالة Initial.');
    }

    final path = _pathFor(player.color);

    final startingPosition = path.startingPosition;

    final updatedToken = token.copyWith(
      position: startingPosition,
      positionInPath: 0,
      state: SafeCells.contains(startingPosition)
          ? LudoTokenState.safe
          : LudoTokenState.normal,
      homeEntryPending: false,
    );

    final updatedTokens = [...player.tokens];

    updatedTokens[tokenIndex] = updatedToken;

    final updatedPlayer = player.copyWith(tokens: updatedTokens);

    final updatedPlayers = [..._state.players];

    updatedPlayers[playerIndex] = updatedPlayer;

    _state = _state.copyWith(players: updatedPlayers);
  }

  // ============================================================
  // NORMAL TOKEN MOVEMENT
  // ============================================================

  /// Executes a normal Token movement.
  void _executeMoveToken(MoveToken move) {
    final playerIndex = _state.currentPlayerIndex;

    final player = _state.players[playerIndex];

    final tokenIndex = player.tokens.indexWhere(
      (token) => token.id == move.tokenId,
    );

    if (tokenIndex == -1) {
      throw StateError('الـ Token غير موجود.');
    }

    final token = player.tokens[tokenIndex];

    if (token.isInitial || token.isFinished) {
      throw StateError('الـ Token غير قابل للحركة.');
    }

    final path = _pathFor(player.color);

    // ==========================================================
    // DESTINATION
    // ==========================================================

    final destination = _calculateDestinationStep(
      path: path,
      player: player,
      token: token,
      steps: move.steps,
    );

    if (destination == null) {
      throw StateError('الحركة تتجاوز نهاية المسار.');
    }

    final newPathIndex = destination.step;

    final newPosition = path.positionAt(
      step: destination.step,
      useHomeLane: destination.useHomeLane,
    );

    final reachesFinish = destination.step == LudoPath.finishStep;

    // IMPORTANT:
    //
    // Use the actual route interpretation calculated above.
    //
    // Do not infer Step 51 from its number alone.
    final isHomeLane = destination.useHomeLane;

    // ==========================================================
    // CAPTURE
    // ==========================================================

    var captureOccurred = false;

    if (!reachesFinish && !isHomeLane) {
      captureOccurred = _applyCaptureIfNeeded(
        attackerPlayerId: player.playerId,
        destination: newPosition,
      );
    }

    _lastMoveWasCapture = captureOccurred;

    final rules = _state.rules;

    final nextCaptureCount = captureOccurred
        ? rules.clampCaptures(player.captureCount + 1)
        : player.captureCount;

    final homeLaneWasOpen = rules.homeLaneOpen(player.captureCount);
    final homeLaneOpensNow = rules.homeLaneOpen(nextCaptureCount);

    // A token reaching the finish earns a bonus roll in modes that give
    // one; when it also finishes the player, the turn ends instead.
    _lastMoveEarnedHomeBonus = reachesFinish && rules.bonusRollOnTokenHome;

    // ==========================================================
    // HOME ENTRY PENDING
    // ==========================================================
    //
    // Special rule:
    //
    // If THIS token performs the capture that OPENS the home lane
    // (the first capture in Fast mode) on Main Loop Step 51, it does
    // NOT immediately enter Home Lane.
    //
    // Instead:
    //
    //   51(Main)
    //      ↓
    //   0
    //      ↓
    //   ...
    //      ↓
    //   50
    //      ↓
    //   51(Home)
    //
    final shouldDelayHomeEntry =
        captureOccurred &&
        !homeLaneWasOpen &&
        homeLaneOpensNow &&
        newPathIndex == LudoPath.lastMainLoopStep &&
        !isHomeLane;

    final nextHomeEntryPending = reachesFinish
        ? false
        : isHomeLane
        ? false
        : shouldDelayHomeEntry
        ? true
        : token.homeEntryPending;

    // ==========================================================
    // TOKEN STATE
    // ==========================================================

    final nextTokenState = reachesFinish
        ? LudoTokenState.finished
        : isHomeLane
        ? LudoTokenState.safe
        : SafeCells.contains(newPosition)
        ? LudoTokenState.safe
        : LudoTokenState.normal;

    final updatedToken = token.copyWith(
      position: newPosition,
      positionInPath: newPathIndex,
      state: nextTokenState,
      homeEntryPending: nextHomeEntryPending,
    );

    final updatedTokens = [...player.tokens];

    updatedTokens[tokenIndex] = updatedToken;

    // ==========================================================
    // PLAYER CAPTURE STATUS
    // ==========================================================
    //
    // Player-level state:
    //
    // captureCount = captures toward the home locks
    //                (rules decide which lock each count opens)
    //
    // Token-level state:
    //
    // homeEntryPending = "this specific token must complete
    //                     one extra loop before Home Lane"
    //
    final updatedPlayer = player.copyWith(
      tokens: updatedTokens,
      captureCount: nextCaptureCount,
    );

    final updatedPlayers = [..._state.players];

    updatedPlayers[playerIndex] = updatedPlayer;

    _state = _state.copyWith(players: updatedPlayers);

    _recordLockChanges(player.playerId, player.captureCount, nextCaptureCount);
  }

  /// Hunter: logs each home lock that opened or closed when a player's
  /// capture count went from [before] to [after].
  void _recordLockChanges(String playerId, int before, int after) {
    final rules = _state.rules;
    if (before == after || !rules.capturesMatter) return;
    final thresholds = [
      rules.capturesToOpenHomeLane,
      if (rules.hasFinishLock) rules.capturesToFinish,
    ];
    final opened = after > before;
    // Opening goes lower lock then upper; closing goes upper then lower.
    final order = opened
        ? [for (var i = 0; i < thresholds.length; i++) i]
        : [for (var i = thresholds.length - 1; i >= 0; i--) i];
    for (final index in order) {
      final threshold = thresholds[index];
      if (threshold <= 0) continue;
      final crossed = opened
          ? before < threshold && after >= threshold
          : before >= threshold && after < threshold;
      if (!crossed) continue;
      _record(
        (r) => r.addEvent(
          MatchEvent(
            type: opened
                ? MatchEventType.lockOpened
                : MatchEventType.lockClosed,
            turn: r.turns,
            playerId: playerId,
            lock: index + 1,
          ),
        ),
      );
    }
  }

  // ============================================================
  // CAPTURE
  // ============================================================

  /// Captures exactly one enemy token on
  /// an ordinary non-safe Main Loop cell.
  ///
  /// Returns true when a capture happened.
  ///
  /// IMPORTANT:
  /// The defender returns to Home / Initial.
  /// It does NOT return to its Starting Cell.
  bool _applyCaptureIfNeeded({
    required String attackerPlayerId,
    required Position destination,
  }) {
    // Safe cells cannot be captured.
    if (SafeCells.contains(destination)) {
      return false;
    }

    // Home Lane cannot contain captures.
    //
    // We check all Home Lanes because physical positions
    // belonging to Home Lane are never valid capture targets.
    for (final player in _state.players) {
      final path = _pathFor(player.color);

      if (path.homePath.contains(destination)) {
        return false;
      }
    }

    for (
      var playerIndex = 0;
      playerIndex < _state.players.length;
      playerIndex++
    ) {
      final player = _state.players[playerIndex];

      if (player.playerId == attackerPlayerId) {
        continue;
      }

      final tokenIndex = player.tokens.indexWhere(
        (token) =>
            !token.isInitial &&
            !token.isFinished &&
            token.position == destination,
      );

      if (tokenIndex == -1) {
        continue;
      }

      final defenderToken = player.tokens[tokenIndex];

      // ========================================================
      // RESET DEFENDER TO HOME
      // ========================================================
      //
      // This is intentionally:
      //
      // positionInPath = -1
      // state = initial
      // position = (0, 0)
      //
      // It does NOT use defenderPath.startingPosition.

      final resetToken = defenderToken.copyWith(
        position: const Position(row: 0, column: 0),
        positionInPath: -1,
        state: LudoTokenState.initial,
        homeEntryPending: false,
      );

      final updatedTokens = [...player.tokens];

      updatedTokens[tokenIndex] = resetToken;

      // Hunter: being captured closes one home lock again
      // (the upper one first, then the lower one).
      final rules = _state.rules;
      final nextCaptureCount = rules.loseCaptureWhenCaptured
          ? rules.clampCaptures(player.captureCount - 1)
          : player.captureCount;

      // When the home lane closes again, "must finish one more lap"
      // means nothing any more (the lane is closed for every token).
      final laneClosedNow =
          rules.homeLaneOpen(player.captureCount) &&
          !rules.homeLaneOpen(nextCaptureCount);

      final updatedPlayer = player.copyWith(
        tokens: laneClosedNow
            ? updatedTokens
                  .map((token) => token.copyWith(homeEntryPending: false))
                  .toList(growable: false)
            : updatedTokens,
        captureCount: nextCaptureCount,
      );

      final updatedPlayers = [..._state.players];

      updatedPlayers[playerIndex] = updatedPlayer;

      _state = _state.copyWith(players: updatedPlayers);

      final defender = player.playerId;
      _record(
        (r) => r
            .updateTally(
              attackerPlayerId,
              (t) => t.copyWith(captures: t.captures + 1),
            )
            .updateTally(
              defender,
              (t) => t.copyWith(timesCaptured: t.timesCaptured + 1),
            )
            .addEvent(
              MatchEvent(
                type: MatchEventType.capture,
                turn: r.turns,
                playerId: attackerPlayerId,
                otherPlayerId: defender,
              ),
            ),
      );
      _recordLockChanges(defender, player.captureCount, nextCaptureCount);

      return true;
    }

    return false;
  }

  // ============================================================
  // PLAYER FINISH / RANKING
  // ============================================================

  /// A player finishes when [GameRules.tokensToFinish] of their tokens
  /// reached the finish (Fast: the first one; Classic: all four).
  bool _hasPlayerFinished(LudoPlayer player) {
    return _state.finishedTokensOf(player) >= _state.rules.tokensToFinish;
  }

  /// Registers the next player rank.
  ///
  /// finishedPlayerIds order = rank order.
  void _registerPlayerFinished(String playerId) {
    if (_state.finishedPlayerIds.contains(playerId)) {
      return;
    }

    _state = _state.copyWith(
      finishedPlayerIds: [..._state.finishedPlayerIds, playerId],
    );
  }

  /// عدد اللاعبين الذين يجب أن يصلوا إلى Finish
  /// حتى تنتهي المباراة.
  ///
  /// 2 لاعبين -> 1
  /// 3 لاعبين -> 2
  /// 4 لاعبين -> 3
  ///
  /// Players who withdrew do not count: with one of four gone, two
  /// finishers end the match.
  int get _requiredFinishedPlayers {
    if (_state.players.length <= 1) {
      return 1;
    }

    return _state.activePlayersCount - 1;
  }

  /// هل وصلت المباراة إلى العدد المطلوب من اللاعبين
  /// الذين أنهوا اللعبة فعليًا؟
  bool get _matchEndReached {
    return _state.finishedPlayerIds.length >= _requiredFinishedPlayers;
  }

  /// بعد ما اللاعب يخلص (وصّل عدد القطع المطلوب):
  /// جميع Tokens الأخرى تعود إلى Home.
  ///
  /// الـ Token الذي وصل Finish يظل كما هو.
  void _resetRemainingTokensAfterPlayerFinish(String playerId) {
    final playerIndex = _state.players.indexWhere(
      (player) => player.playerId == playerId,
    );

    if (playerIndex == -1) {
      throw StateError('اللاعب غير موجود.');
    }

    final player = _state.players[playerIndex];

    final updatedTokens = player.tokens
        .map((token) {
          // Token الذي وصل Finish يظل في Finish.
          if (token.isFinished) {
            return token;
          }

          // كل Token آخر يرجع إلى Home.
          return token.copyWith(
            position: const Position(row: 0, column: 0),
            positionInPath: -1,
            state: LudoTokenState.initial,
            homeEntryPending: false,
          );
        })
        .toList(growable: false);

    final updatedPlayer = player.copyWith(tokens: updatedTokens);

    final updatedPlayers = [..._state.players];

    updatedPlayers[playerIndex] = updatedPlayer;

    _state = _state.copyWith(players: updatedPlayers);
  }

  // ============================================================
  // TURN TRANSITIONS
  // ============================================================

  LudoGameState _finishTurnWithoutMove() {
    return _moveToNextPlayer();
  }

  LudoGameState _cancelTurnAndMoveNext() {
    _lastMoveWasCapture = false;
    _lastMoveEarnedHomeBonus = false;

    return _moveToNextPlayer();
  }

  /// Moves to the next unfinished player.
  LudoGameState _moveToNextPlayer() {
    if (_state.isFinished) {
      return _state;
    }

    if (_state.players.isEmpty) {
      throw StateError('اللعبة لا تحتوي على لاعبين.');
    }

    if (_matchEndReached) {
      _state = _state.copyWith(
        isFinished: true,
        turnState: _state.turnState.copyWith(
          availableRolls: const AvailableRolls(),
          phase: TurnPhase.completed,
        ),
      );

      return _state;
    }

    final totalPlayers = _state.players.length;

    for (var offset = 1; offset <= totalPlayers; offset++) {
      final nextIndex = (_state.currentPlayerIndex + offset) % totalPlayers;

      final nextPlayer = _state.players[nextIndex];

      if (_state.isOut(nextPlayer.playerId)) {
        continue;
      }

      // Back around to (or past) the starter: every remaining player had
      // a turn. Seat order counts from the starter, not from seat 1.
      final roundDone =
          _state.turnOrderOf(nextIndex) <=
          _state.turnOrderOf(_state.currentPlayerIndex);
      _record(
        (r) => r.copyWith(
          turns: r.turns + 1,
          rounds: roundDone ? r.rounds + 1 : r.rounds,
        ),
      );

      if (_state.limitReached) {
        _endByLimit();
        return _state;
      }

      _state = _state.copyWith(
        currentPlayerIndex: nextIndex,
        turnState: TurnState.initial(nextPlayer.playerId),
      );

      _lastMoveWasCapture = false;
      _lastMoveEarnedHomeBonus = false;

      return _state;
    }

    // Safety fallback.
    _state = _state.copyWith(
      isFinished: true,
      turnState: _state.turnState.copyWith(phase: TurnPhase.completed),
    );

    _lastMoveWasCapture = false;

    return _state;
  }

  // ============================================================
  // WITHDRAWAL
  // ============================================================

  /// Whether [playerId] may still withdraw: a person (computer players
  /// never withdraw), the match is running and they neither finished nor
  /// withdrew already.
  bool canWithdraw(String playerId) =>
      !BotPlayers.isBot(playerId) &&
      _state.isStarted &&
      !_state.isFinished &&
      _state.getPlayerById(playerId) != null &&
      !_state.isOut(playerId);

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
        stillPlaying.isNotEmpty &&
        stillPlaying.every((p) => BotPlayers.isBot(p.playerId));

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
  // ROLL MANAGEMENT
  // ============================================================

  TurnState _consumeRoll(int rollSequence) {
    if (!_state.turnState.availableRolls.containsSequence(rollSequence)) {
      throw StateError('الرمية المطلوبة غير متاحة للاستهلاك.');
    }

    return _state.turnState.copyWith(
      availableRolls: _state.turnState.availableRolls.removeBySequence(
        rollSequence,
      ),
    );
  }

  // ============================================================
  // PATH
  // ============================================================

  LudoPath _pathFor(LudoPlayerColor color) {
    return LudoPaths.forColor(color);
  }

  // ============================================================
  // MOVE COMPARISON
  // ============================================================

  bool _sameMove(MoveOption a, MoveOption b) {
    if (a.runtimeType != b.runtimeType) {
      return false;
    }

    if (a is MoveToken && b is MoveToken) {
      return a.tokenId == b.tokenId &&
          a.steps == b.steps &&
          a.rollSequence == b.rollSequence;
    }

    if (a is ExitToken && b is ExitToken) {
      return a.tokenId == b.tokenId && a.rollSequence == b.rollSequence;
    }

    return false;
  }

  // ============================================================
  // MATCH PREPARATION
  // ============================================================

  /// Puts tokens #0..#(startTokensOut - 1) on the Starting Cell
  /// (Fast: token #0; Classic: none). The others remain Initial.
  LudoPlayer _preparePlayer(LudoPlayer player) {
    if (player.tokens.isEmpty) {
      throw StateError('اللاعب ${player.playerId} لا يملك أي Token.');
    }

    final path = _pathFor(player.color);
    final startingPosition = path.startingPosition;
    final startOut = _state.rules.startTokensOut;

    final updatedTokens = [...player.tokens];

    for (var index = 0; index < startOut; index++) {
      final tokenListIndex = updatedTokens.indexWhere(
        (token) => token.tokenIndex == index,
      );

      if (tokenListIndex == -1) {
        throw StateError('اللاعب ${player.playerId} لا يملك Token رقم $index.');
      }

      final token = updatedTokens[tokenListIndex];

      if (!token.isInitial) continue;

      updatedTokens[tokenListIndex] = token.copyWith(
        position: startingPosition,
        positionInPath: 0,
        state: SafeCells.contains(startingPosition)
            ? LudoTokenState.safe
            : LudoTokenState.normal,
        homeEntryPending: false,
      );
    }

    return player.copyWith(
      tokens: updatedTokens,
      captureCount: _state.rules.clampCaptures(player.captureCount),
    );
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
