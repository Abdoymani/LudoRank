import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_session.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_position.dart';

/// Plays the computer players' turns: waits as if thinking, then rolls or
/// picks a move. It never touches the engine: [onRoll] rolls like a
/// person, and [onMove] offers the move to the board like any automatic
/// move.
class BotTurnDriver {
  BotTurnDriver({
    required this.session,
    required this.mayAct,
    required this.onRoll,
    required this.onMove,
  });

  /// The open match.
  final MatchGameSession? Function() session;

  /// It is a computer player's turn and nothing holds it back.
  final bool Function() mayAct;

  final VoidCallback onRoll;
  final void Function(MoveOption move) onMove;

  /// The computer player's brain (tests can pass a weaker or faster one).
  LudoBot bot = const LudoBot();

  /// How long the computer "thinks" before each roll and each move, so
  /// people can follow it.
  static const Duration delay = Duration(milliseconds: 750);

  Timer? _timer;

  /// Starts thinking if it may act and is not thinking already.
  void schedule() {
    if (_timer != null || !mayAct()) return;
    final expectedSession = session();
    if (expectedSession == null) return;
    final expected = expectedSession.state;
    _timer = Timer(delay, () {
      _timer = null;
      if (!mayAct() ||
          !identical(session(), expectedSession) ||
          !samePosition(expectedSession.state, expected)) {
        // The match changed meanwhile: think again about what is there now.
        schedule();
        return;
      }
      _act(expectedSession);
    });
  }

  void _act(MatchGameSession session) {
    final turn = session.state.turnState;
    if (turn.isRolling) {
      onRoll();
      return;
    }
    if (!turn.isPlaying) return;
    final moves = session.engine.getValidMoves();
    if (moves.isEmpty) return;
    MoveOption move;
    try {
      move = bot.chooseMove(session.state);
    } catch (e) {
      // Never leave the match stuck on the computer's turn: play the first
      // legal move instead.
      debugPrint('Bot move failed, playing the first legal move: $e');
      move = moves.first;
    }
    onMove(move);
  }

  /// Stops thinking.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}
