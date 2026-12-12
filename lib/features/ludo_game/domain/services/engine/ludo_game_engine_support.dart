part of '../ludo_game_engine.dart';

// Part of ludo_game_engine.dart: code moved out of LudoGameEngine as it
// was (private members only, as extension methods in the same library).

/// Using up rolls, comparing moves, and preparing the players.
extension _EngineSupport on LudoGameEngine {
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

    final path = LudoPaths.forColor(player.color);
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
}
