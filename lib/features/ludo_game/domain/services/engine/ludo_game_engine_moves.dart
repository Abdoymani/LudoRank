part of '../ludo_game_engine.dart';

// Part of ludo_game_engine.dart: code moved out of LudoGameEngine as it
// was (private members only, as extension methods in the same library).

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

/// Which moves a token has, where it lands, and blocks.
extension _EngineMoves on LudoGameEngine {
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

    final path = LudoPaths.forColor(player.color);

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
}
