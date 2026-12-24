import 'dart:convert';

import 'package:equatable/equatable.dart';

import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/engine_action.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

/// The kinds of match_actions rows. [dbValue] is stored: never change it.
enum RecordedActionKind {
  roll('roll'),
  move('move'),
  withdraw('withdraw'),

  /// The length limit ended the match with the action before. A mark only:
  /// the engine ends the match by itself.
  limitEnd('limit_end');

  const RecordedActionKind(this.dbValue);

  final String dbValue;

  /// Throws [FormatException] for a kind this version does not know.
  static RecordedActionKind fromDb(String value) => values.firstWhere(
    (kind) => kind.dbValue == value,
    orElse: () => throw FormatException('action kind', value),
  );
}

/// The token a recorded move played, and with which die.
final class RecordedMove extends Equatable {
  /// 0..3, the token's index among its player's tokens.
  final int tokenIndex;

  /// The die's place in the turn ([MoveOption.rollSequence]).
  final int rollSequence;

  /// Null when the token left home ([ExitToken]).
  final int? steps;

  const RecordedMove({
    required this.tokenIndex,
    required this.rollSequence,
    this.steps,
  });

  /// `[tokenIndex, rollSequence, steps]`, without the steps when the token
  /// left home. Short on purpose: a match has hundreds of moves.
  String encode() => jsonEncode([tokenIndex, rollSequence, ?steps]);

  /// Throws [FormatException] when [source] is not from [encode].
  factory RecordedMove.decode(String source) {
    return switch (jsonDecode(source)) {
      [final int token, final int roll] when _isToken(token) && roll >= 1 =>
        RecordedMove(tokenIndex: token, rollSequence: roll),
      [final int token, final int roll, final int steps]
          when _isToken(token) && roll >= 1 && _isDie(steps) =>
        RecordedMove(tokenIndex: token, rollSequence: roll, steps: steps),
      _ => throw FormatException('recorded move', source),
    };
  }

  static bool _isToken(int index) => index >= 0 && index <= 3;

  @override
  List<Object?> get props => [tokenIndex, rollSequence, steps];
}

bool _isDie(int value) => value >= 1 && value <= 6;

/// One thing that happened in a match (one match_actions row).
final class RecordedAction extends Equatable {
  final RecordedActionKind kind;

  /// The seat that acted. Null for [RecordedActionKind.limitEnd] only.
  final int? seat;

  /// What the die showed ([RecordedActionKind.roll] only).
  final int? dice;

  /// [RecordedActionKind.move] only.
  final RecordedMove? move;

  /// Done by the computer or by auto-move, not by the player's tap.
  final bool automatic;

  /// Seconds of play counted between the action before and this one.
  final int playSeconds;

  /// Throws [FormatException] when the values do not make an action of
  /// this [kind].
  RecordedAction({
    required this.kind,
    this.seat,
    this.dice,
    this.move,
    this.automatic = false,
    this.playSeconds = 0,
  }) {
    final seat = this.seat, dice = this.dice;
    final fits = switch (kind) {
      RecordedActionKind.roll => dice != null && _isDie(dice) && move == null,
      RecordedActionKind.move => dice == null && move != null,
      RecordedActionKind.withdraw ||
      RecordedActionKind.limitEnd => dice == null && move == null,
    };
    final seatFits = kind == RecordedActionKind.limitEnd
        ? seat == null
        : seat != null && seat >= 1 && seat <= 4;
    if (!fits || !seatFits || playSeconds < 0) {
      throw FormatException('recorded action', props);
    }
  }

  @override
  List<Object?> get props => [kind, seat, dice, move, automatic, playSeconds];
}

/// Actions to save with the board they led to.
typedef UnsavedActions = ({
  /// The place of the first one in the match (1 = the match's first).
  int firstSeq,
  List<RecordedAction> actions,
});

/// A recorded match: the board before the first roll and everything that
/// happened after it.
class MatchRecording {
  final LudoGameState initialState;

  /// [LudoGameEngine.engineVersion] the match was played with.
  final int engineVersion;

  final List<RecordedAction> actions;

  const MatchRecording({
    required this.initialState,
    required this.engineVersion,
    required this.actions,
  });

  /// Plays the match again and returns the board after each roll, move and
  /// withdrawal, in order.
  ///
  /// Throws [StateError] when the first board is not of a new match, the
  /// actions do not fit the board, a roll or a move is not from the player
  /// whose turn it was, the end by the limit is marked where it did not
  /// happen (or not marked where it did), or the match was played with
  /// another engine version.
  List<LudoGameState> replay() {
    if (engineVersion != LudoGameEngine.engineVersion) {
      throw StateError('recorded with engine version $engineVersion');
    }
    // Something happened before it (a turn, play time, the end): the actions
    // are not the whole match.
    if (initialState.record != MatchRecord.empty || initialState.isFinished) {
      throw StateError('the first board is not of a new match');
    }
    final engineActions = <EngineAction>[];
    // What happened on the board, and its place in [engineActions]: play
    // time is an engine action of its own, but not something on the board.
    final played = <(int, RecordedAction)>[];
    for (final action in actions) {
      if (action.playSeconds > 0) {
        engineActions.add(PlayTimeAction(action.playSeconds));
      }
      final engineAction = _engineAction(action);
      if (engineAction == null) continue;
      played.add((engineActions.length, action));
      engineActions.add(engineAction);
    }
    final states = LudoGameEngine.replay(
      initial: initialState,
      actions: engineActions,
    );
    // The engine plays a roll for whoever's turn it is, so a wrong seat
    // would only show in the replay.
    for (final (place, action) in played) {
      final before = place == 0 ? initialState : states[place - 1];
      if (action.kind != RecordedActionKind.withdraw &&
          action.seat != before.currentPlayer.seat) {
        throw StateError('seat ${action.seat} acted out of turn');
      }
    }
    _checkLimitEnd((states.lastOrNull ?? initialState).endedByLimit);
    return [for (final (place, _) in played) states[place]];
  }

  /// The mark comes once, right after the action the limit ended the match
  /// with, and only then.
  void _checkLimitEnd(bool endedByLimit) {
    final mark = actions.indexWhere(
      (action) => action.kind == RecordedActionKind.limitEnd,
    );
    if (mark != (endedByLimit ? actions.length - 1 : -1)) {
      throw StateError('the end by the limit is marked at $mark');
    }
  }

  EngineAction? _engineAction(RecordedAction action) {
    LudoPlayer player() => initialState.players.firstWhere(
      (player) => player.seat == action.seat,
      orElse: () => throw StateError('no player in seat ${action.seat}'),
    );
    switch (action.kind) {
      case RecordedActionKind.roll:
        return RollAction(action.dice!);
      case RecordedActionKind.move:
        final move = action.move!;
        final tokenId = player().tokens
            .firstWhere((token) => token.tokenIndex == move.tokenIndex)
            .id;
        final steps = move.steps;
        return MoveAction(
          steps == null
              ? ExitToken(tokenId: tokenId, rollSequence: move.rollSequence)
              : MoveToken(
                  tokenId: tokenId,
                  steps: steps,
                  rollSequence: move.rollSequence,
                ),
        );
      case RecordedActionKind.withdraw:
        return WithdrawAction(player().playerId);
      case RecordedActionKind.limitEnd:
        return null;
    }
  }

  /// All the play time the actions hold.
  int get playSeconds =>
      actions.fold(0, (total, action) => total + action.playSeconds);

  /// Whether playing the match again ends on [state], so the recording can
  /// go on from there. Seconds saved after the last action are not in any
  /// action yet, so they may differ. Throws like [replay], or whatever the
  /// engine throws on a first board that makes no sense.
  bool endsOn(LudoGameState state) {
    // Taken off one by one: added up, broken values could pass the largest
    // number there is and look small again.
    var secondsLeft = state.record.playSeconds;
    for (final action in actions) {
      if (action.playSeconds > secondsLeft) return false;
      secondsLeft -= action.playSeconds;
    }
    final last = replay().lastOrNull ?? initialState;
    return last.copyWith(
          record: last.record.copyWith(playSeconds: state.record.playSeconds),
        ) ==
        state;
  }
}
