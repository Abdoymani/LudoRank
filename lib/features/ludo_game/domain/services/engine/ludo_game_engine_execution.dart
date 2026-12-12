part of '../ludo_game_engine.dart';

// Part of ludo_game_engine.dart: code moved out of LudoGameEngine as it
// was (private members only, as extension methods in the same library).

/// Carrying out a move: leaving home, walking, captures and the locks they open.
extension _EngineExecution on LudoGameEngine {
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

    final path = LudoPaths.forColor(player.color);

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

    final path = LudoPaths.forColor(player.color);

    // ==========================================================
    // DESTINATION
    // ==========================================================

    final destination = MoveGenerator(_state).destinationStep(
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
      final path = LudoPaths.forColor(player.color);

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
}
