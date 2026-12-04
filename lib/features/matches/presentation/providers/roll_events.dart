import 'package:flutter/foundation.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';

/// A roll whose die is tumbling on the roller's card.
@immutable
class DiceRollAnimation {
  /// Changes with every roll, so the card restarts its animation.
  final int id;

  /// Who rolled: their card keeps showing while the die tumbles, even if
  /// the roll passed the turn.
  final String playerId;

  /// The value the die stops on.
  final int value;

  /// The roller's turn before this roll (what their card shows meanwhile).
  final TurnState turnStateBefore;

  final Duration duration;

  const DiceRollAnimation({
    required this.id,
    required this.playerId,
    required this.value,
    required this.turnStateBefore,
    required this.duration,
  });

  @override
  bool operator ==(Object other) =>
      other is DiceRollAnimation && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A roll that ended the turn without a move, shown briefly to the players.
@immutable
class RollNotice {
  final String playerId;
  final String playerName;
  final int value;

  /// True when this was the third six (the whole turn is cancelled).
  final bool turnCancelled;

  const RollNotice({
    required this.playerId,
    required this.playerName,
    required this.value,
    required this.turnCancelled,
  });
}
