import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:ludo_rank/features/matches/domain/services/match_game_session.dart';

/// Counts the seconds of play of a match with a time limit. It adds them to
/// the engine, which decides when the limit is reached.
class MatchLengthClock {
  MatchLengthClock({
    required this.session,
    required this.isPaused,
    required this.onLastTurn,
  });

  /// The open match.
  final MatchGameSession? Function() session;

  /// True while seconds must not count although the match is on screen (a
  /// failed save blocks play).
  final bool Function() isPaused;

  /// The limit was just reached: the turn being played is the last one.
  final VoidCallback onLastTurn;

  /// Updated every second without rebuilding the whole screen.
  final ValueNotifier<int> playSeconds = ValueNotifier<int>(0);

  Timer? _timer;

  /// A match just opened: shows the seconds already played in it.
  void showSaved() {
    playSeconds.value = session()?.state.record.playSeconds ?? 0;
  }

  /// Ticks only while [running] and the match has a time limit and is not
  /// finished. Call it whenever one of these changes.
  void sync({required bool running}) {
    final session = this.session();
    final shouldRun =
        running &&
        session != null &&
        session.state.limit.minutes != null &&
        !session.isFinished;
    if (shouldRun) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } else {
      _stop();
    }
  }

  void _tick() {
    final session = this.session();
    if (session == null || session.isFinished) {
      _stop();
      return;
    }
    if (isPaused()) return;
    final wasReached = session.state.limitReached;
    session.engine.addPlayTime(1);
    playSeconds.value = session.state.record.playSeconds;
    if (!wasReached && session.state.limitReached) onLastTurn();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _stop();
    playSeconds.dispose();
  }
}
