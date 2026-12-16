import '../constants/ludo_paths.dart';
import '../constants/safe_cells.dart';
import '../entities/ludo_player.dart';
import '../entities/ludo_token.dart';
import '../entities/position.dart';
import '../models/dice_roll.dart';
import '../models/ludo_game_state.dart';
import '../models/move_option.dart';
import '../models/turn_state.dart';
import 'ludo_move_tracer.dart';

/// نتيجة حساب Destination داخل المسار.
///
/// نحتاج الاثنين معًا لأن Step 51 له تفسيرين:
///
/// - Main Loop Step 51
/// - Home Lane Step 51
///
/// لذلك لا يكفي أن نرجع رقم Step فقط.
class PathDestination {
  final int step;

  /// true  = Step محسوب على مسار Home Lane
  /// false = Step محسوب على Main Loop
  final bool useHomeLane;

  const PathDestination({required this.step, required this.useHomeLane});
}

/// The legal moves in a [LudoGameState], without changing it: which
/// moves each token has with each roll, where a move lands, and blocks.
///
/// [LudoGameEngine] asks it for every move list and destination; the bot,
/// a replay or a check can use it on any state without an engine.
class MoveGenerator {
  final LudoGameState state;

  const MoveGenerator(this.state);

  /// The current player's legal moves (none unless the match is in its
  /// playing phase with rolls left).
  List<MoveOption> validMoves() {
    final turn = state.turnState;

    if (!state.isStarted || state.isFinished) {
      return const [];
    }

    if (turn.phase != TurnPhase.playing) {
      return const [];
    }

    if (turn.availableRolls.isEmpty) {
      return const [];
    }

    final player = state.currentPlayer;

    final moves = <MoveOption>[];

    for (final roll in turn.availableRolls.rolls) {
      for (final token in player.tokens) {
        final move = optionFor(player: player, token: token, roll: roll);

        if (move != null) {
          moves.add(move);
        }
      }
    }

    return List.unmodifiable(moves);
  }

  // ============================================================
  // MOVE CALCULATION
  // ============================================================

  MoveOption? optionFor({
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

    final destination = destinationStep(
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

    if (isBlockedDestination(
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

  PathDestination? destinationStep({
    required LudoPath path,
    required LudoPlayer player,
    required LudoToken token,
    required int steps,
  }) {
    // المنطق كله في LudoMoveTracer عشان الأنيميشن يستخدم نفس الحساب.
    final trace = LudoMoveTracer.trace(
      path: path,
      homeLaneOpen: state.homeLaneOpenForToken(player, token),
      finishOpen: state.finishOpenFor(player),
      token: token,
      steps: steps,
    );

    if (trace == null || trace.isEmpty) {
      return null;
    }

    final last = trace.last;

    return PathDestination(step: last.step, useHomeLane: last.useHomeLane);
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
  bool isBlockedDestination({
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

    for (final otherPlayer in state.players) {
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
