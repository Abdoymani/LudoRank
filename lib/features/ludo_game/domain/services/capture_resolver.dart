import '../constants/ludo_paths.dart';
import '../constants/safe_cells.dart';
import '../entities/ludo_player.dart';
import '../entities/ludo_token.dart';
import '../entities/position.dart';
import '../models/ludo_game_state.dart';

/// A capture found by [CaptureResolver]: the captured player as they were
/// and as they are after it (the token back home, and in Hunter one
/// capture less).
class CaptureOutcome {
  /// The captured player's index in [LudoGameState.players].
  final int playerIndex;

  final LudoPlayer before;

  final LudoPlayer after;

  const CaptureOutcome({
    required this.playerIndex,
    required this.before,
    required this.after,
  });
}

/// Whether a token landing on a cell captures, and what that does to the
/// captured player, without changing [state]. The engine applies the
/// outcome and records it.
class CaptureResolver {
  final LudoGameState state;

  const CaptureResolver(this.state);

  /// Captures exactly one enemy token on
  /// an ordinary non-safe Main Loop cell.
  ///
  /// Returns null when nothing is captured.
  ///
  /// IMPORTANT:
  /// The defender returns to Home / Initial.
  /// It does NOT return to its Starting Cell.
  CaptureOutcome? captureAt({
    required String attackerPlayerId,
    required Position destination,
  }) {
    // Safe cells cannot be captured.
    if (SafeCells.contains(destination)) {
      return null;
    }

    // Home Lane cannot contain captures.
    //
    // We check all Home Lanes because physical positions
    // belonging to Home Lane are never valid capture targets.
    for (final player in state.players) {
      final path = LudoPaths.forColor(player.color);

      if (path.homePath.contains(destination)) {
        return null;
      }
    }

    for (
      var playerIndex = 0;
      playerIndex < state.players.length;
      playerIndex++
    ) {
      final player = state.players[playerIndex];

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
      final rules = state.rules;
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

      return CaptureOutcome(
        playerIndex: playerIndex,
        before: player,
        after: updatedPlayer,
      );
    }

    return null;
  }
}
