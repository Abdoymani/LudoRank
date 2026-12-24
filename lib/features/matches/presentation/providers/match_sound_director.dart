import 'dart:async';

import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/matches/presentation/providers/game_sound_events.dart';

/// Plays the sounds and vibrations of rolls and moves. [GameSoundEvents]
/// decides which ones; this class owns their timing.
class MatchSoundDirector {
  MatchSoundDirector(this._player);

  /// Null in tests (silent).
  final GameSoundPlayer? _player;

  final List<Timer> _timers = <Timer>[];

  /// A roll took the match from [before] to [after].
  void rolled(LudoGameState before, LudoGameState after) {
    final player = _player;
    if (player == null) return;
    final sounds = GameSoundEvents.forRoll(before, after);
    // Follow-up sounds (six, cancelled) wait for the dice rattle to end.
    for (var i = 0; i < sounds.length; i++) {
      final sound = sounds[i];
      if (i == 0) {
        player.play(sound);
      } else {
        late final Timer timer;
        timer = Timer(Duration(milliseconds: 420 * i), () {
          _timers.remove(timer);
          player.play(sound);
        });
        _timers.add(timer);
      }
    }
  }

  /// [move] took the match from [before] to [after].
  void moved(LudoGameState before, LudoGameState after, MoveOption move) {
    final sound = GameSoundEvents.forMove(before, after, move);
    if (sound != null) _player?.play(sound);
    final haptic = GameSoundEvents.hapticFor(sound);
    if (haptic != null) _player?.haptic(haptic);
  }

  /// Drops the sounds still waiting.
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }
}
