part of '../ludo_game_engine.dart';

// Part of ludo_game_engine.dart: code moved out of LudoGameEngine as it
// was (private members only, as extension methods in the same library).

/// Players finishing, and passing the turn (or ending at the length limit).
extension _EngineTurns on LudoGameEngine {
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
}
