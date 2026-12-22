import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';

import '../entities/match_recording.dart';

/// Actions to save with the board they led to.
typedef UnsavedActions = ({
  /// The place of the first one in the match (1 = the match's first).
  int firstSeq,
  List<RecordedAction> actions,
});

/// Remembers what happened in the open match until it is saved with the
/// board. An action whose save failed stays here for the retry.
class MatchRecorder {
  /// For a match that has just started, or that goes on after
  /// [savedActions] actions holding [savedPlaySeconds] of play.
  MatchRecorder({int savedActions = 0, int savedPlaySeconds = 0})
    : _saved = savedActions,
      _playSeconds = savedPlaySeconds;

  int _saved;
  int _playSeconds;
  final List<RecordedAction> _unsaved = [];

  UnsavedActions get unsaved =>
      (firstSeq: _saved + 1, actions: List.unmodifiable(_unsaved));

  /// [saved] is in the database now. Actions added meanwhile stay.
  void markSaved(UnsavedActions saved) {
    final last = saved.firstSeq - 1 + saved.actions.length;
    if (last <= _saved) return;
    _unsaved.removeRange(0, last - _saved);
    _saved = last;
  }

  /// The player whose turn it is in [before] rolled [value].
  void rolled(LudoGameState before, LudoGameState after, int value) => _add(
    before,
    after,
    kind: RecordedActionKind.roll,
    seat: before.currentPlayer.seat,
    dice: value,
    automatic: before.currentPlayer.isBot,
  );

  /// The player whose turn it is in [before] played [move].
  void moved(
    LudoGameState before,
    LudoGameState after,
    MoveOption move, {
    required bool automatic,
  }) {
    final player = before.currentPlayer;
    int indexOf(String tokenId) =>
        player.tokens.firstWhere((token) => token.id == tokenId).tokenIndex;
    _add(
      before,
      after,
      kind: RecordedActionKind.move,
      seat: player.seat,
      move: switch (move) {
        MoveToken(:final tokenId, :final steps, :final rollSequence) =>
          RecordedMove(
            tokenIndex: indexOf(tokenId),
            rollSequence: rollSequence,
            steps: steps,
          ),
        ExitToken(:final tokenId, :final rollSequence) => RecordedMove(
          tokenIndex: indexOf(tokenId),
          rollSequence: rollSequence,
        ),
      },
      automatic: automatic,
    );
  }

  /// [playerId] withdrew.
  void withdrew(LudoGameState before, LudoGameState after, String playerId) =>
      _add(
        before,
        after,
        kind: RecordedActionKind.withdraw,
        seat: before.players
            .firstWhere((player) => player.playerId == playerId)
            .seat,
      );

  void _add(
    LudoGameState before,
    LudoGameState after, {
    required RecordedActionKind kind,
    required int seat,
    int? dice,
    RecordedMove? move,
    bool automatic = false,
  }) {
    final playSeconds = before.record.playSeconds;
    _unsaved.add(
      RecordedAction(
        kind: kind,
        seat: seat,
        dice: dice,
        move: move,
        automatic: automatic,
        playSeconds: playSeconds - _playSeconds,
      ),
    );
    _playSeconds = playSeconds;
    if (after.endedByLimit) {
      _unsaved.add(RecordedAction(kind: RecordedActionKind.limitEnd));
    }
  }
}
