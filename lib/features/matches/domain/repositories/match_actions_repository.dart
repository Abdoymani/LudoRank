import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';

import '../entities/match_recording.dart';
import '../services/match_recorder.dart';

/// Keeps what a match needs to be replayed. Every write belongs in the
/// transaction that saves the board (or the match status) it goes with.
abstract interface class MatchActionsRepository {
  /// The match [matchId] starts on [initialState] and is recorded.
  Future<void> start(String matchId, LudoGameState initialState);

  /// Adds [actions]. Saving the same ones again changes nothing.
  Future<void> append(String matchId, UnsavedActions actions);

  /// Null when the match was not recorded. Throws [FormatException] when
  /// what is stored cannot be read.
  Future<MatchRecording?> load(String matchId);

  /// Removes the recording of [matchId], if any.
  Future<void> clear(String matchId);
}
