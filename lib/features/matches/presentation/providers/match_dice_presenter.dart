import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_session.dart';
import 'package:ludo_rank/features/matches/presentation/providers/roll_events.dart';

/// Shows a roll after the engine took it: the tumbling die, then a notice
/// if the turn passed without a move.
class MatchDicePresenter {
  MatchDicePresenter({
    required this.animationDuration,
    required this.onChanged,
  });

  /// Display time for [notice].
  static const Duration noticeDuration = Duration(milliseconds: 1400);

  /// How long the die tumbles. Zero turns the animation off.
  final Duration animationDuration;

  final VoidCallback onChanged;

  DiceRollAnimation? _roll;
  Timer? _rollTimer;
  int _rollCount = 0;

  RollNotice? _notice;
  Timer? _noticeTimer;

  /// The roll whose die is still tumbling, shown on the roller's card even
  /// when the turn already passed to the next player.
  DiceRollAnimation? get roll => _roll;

  /// A roll whose turn passed without a move (no legal move or a third
  /// six), which the engine otherwise skips in the same frame.
  RollNotice? get notice => _notice;

  void clearNotice() {
    _notice = null;
    _noticeTimer?.cancel();
  }

  /// Starts the die animation of a roll from [before] (the roller's
  /// state). A roll that passed the turn is announced when the die stops.
  void show(LudoGameState before, MatchGameSession session) {
    final value = session.engine.lastRolledValue;
    if (animationDuration == Duration.zero || value == null) {
      _showNoticeIfTurnPassed(before, session);
      return;
    }

    final roller = before.players[before.currentPlayerIndex];
    _roll = DiceRollAnimation(
      id: ++_rollCount,
      playerId: roller.playerId,
      value: value,
      turnStateBefore: before.turnState,
      duration: animationDuration,
    );
    _rollTimer?.cancel();
    _rollTimer = Timer(animationDuration, () {
      _roll = null;
      _showNoticeIfTurnPassed(before, session);
      onChanged();
    });
  }

  void _showNoticeIfTurnPassed(LudoGameState before, MatchGameSession session) {
    final after = session.state;
    final value = session.engine.lastRolledValue;
    if (value == null ||
        after.isFinished ||
        after.currentPlayerIndex == before.currentPlayerIndex) {
      return;
    }

    final roller = before.players[before.currentPlayerIndex];
    _notice = RollNotice(
      playerId: roller.playerId,
      playerName: roller.name,
      value: value,
      turnCancelled: after.turnCancelledBySixesSince(before),
    );

    _noticeTimer?.cancel();
    _noticeTimer = Timer(noticeDuration, () {
      _notice = null;
      onChanged();
    });
  }

  /// Drops a die still tumbling.
  void stopRoll() {
    _rollTimer?.cancel();
    _roll = null;
  }

  void dispose() {
    _rollTimer?.cancel();
    _noticeTimer?.cancel();
  }
}
