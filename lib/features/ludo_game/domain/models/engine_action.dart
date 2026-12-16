import 'package:equatable/equatable.dart';

import 'move_option.dart';

/// One thing that happened to a match's engine, in order: enough, with the
/// state the match started from, to play the match again exactly
/// ([LudoGameEngine.replay]).
sealed class EngineAction extends Equatable {
  const EngineAction();
}

/// The die was rolled and showed [value] (1..6).
final class RollAction extends EngineAction {
  final int value;

  const RollAction(this.value);

  @override
  List<Object?> get props => [value];
}

/// The current player played [move].
final class MoveAction extends EngineAction {
  final MoveOption move;

  const MoveAction(this.move);

  // MoveOption has no == of its own: compare what the move is.
  @override
  List<Object?> get props => switch (move) {
    MoveToken(:final tokenId, :final steps, :final rollSequence) => [
      'move',
      tokenId,
      steps,
      rollSequence,
    ],
    ExitToken(:final tokenId, :final rollSequence) => [
      'exit',
      tokenId,
      rollSequence,
    ],
  };
}

/// [playerId] withdrew.
final class WithdrawAction extends EngineAction {
  final String playerId;

  const WithdrawAction(this.playerId);

  @override
  List<Object?> get props => [playerId];
}

/// [seconds] of play counted toward a time limit.
final class PlayTimeAction extends EngineAction {
  final int seconds;

  const PlayTimeAction(this.seconds);

  @override
  List<Object?> get props => [seconds];
}
