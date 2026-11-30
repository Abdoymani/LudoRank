import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/ludo_game/domain/constants/ludo_paths.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/available_rolls.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/dice_roll.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

final _green = LudoPaths.green;
final _blue = LudoPaths.blue;

LudoToken _home(String player, int i) => LudoToken(
  id: '$player-$i',
  playerId: player,
  tokenIndex: i,
  position: const Position(row: 0, column: 0),
  positionInPath: -1,
  state: LudoTokenState.initial,
);

LudoToken _at(LudoPath path, String player, int i, int step) => LudoToken(
  id: '$player-$i',
  playerId: player,
  tokenIndex: i,
  position: path.positionAt(step: step, useHomeLane: false),
  positionInPath: step,
  state: LudoTokenState.normal,
);

LudoToken _done(LudoPath path, String player, int i) => LudoToken(
  id: '$player-$i',
  playerId: player,
  tokenIndex: i,
  position: path.finishPosition,
  positionInPath: LudoPath.finishStep,
  state: LudoTokenState.finished,
);

/// Green ('a') to play [rolls] with [mine]; blue ('b') has [theirs].
LudoGameEngine _engine(
  List<LudoToken> mine,
  List<int> rolls, {
  List<LudoToken>? theirs,
  GameRules rules = GameRules.classic,
}) {
  final state = LudoGameState.initial(
    rules: rules,
    players: [
      LudoPlayer(
        id: 'a',
        playerId: 'a',
        name: 'a',
        color: LudoPlayerColor.green,
        seat: 1,
        tokens: mine,
      ),
      LudoPlayer(
        id: 'b',
        playerId: 'b',
        name: 'b',
        color: LudoPlayerColor.blue,
        seat: 2,
        tokens: theirs ?? [for (var i = 0; i < 4; i++) _home('b', i)],
      ),
    ],
  );
  final dice = [
    for (var i = 0; i < rolls.length; i++)
      DiceRoll(value: rolls[i], sequence: i + 1),
  ];
  return LudoGameEngine(
    initialState: state.copyWith(
      isStarted: true,
      turnState: TurnState(
        playerId: 'a',
        rolls: dice,
        availableRolls: AvailableRolls(rolls: dice),
        sixRollCount: rolls.where((r) => r == 6).length,
        phase: TurnPhase.playing,
      ),
    ),
  );
}

void main() {
  test('one legal move is played', () {
    final engine = _engine(
      [_at(_green, 'a', 0, 10), for (var i = 1; i < 4; i++) _home('a', i)],
      [3],
    );
    expect(engine.getValidMoves(), hasLength(1));
    expect(engine.automaticMove(), isA<MoveToken>());
  });

  test('a 6 with every token at home: any of them, so no question', () {
    final engine = _engine([for (var i = 0; i < 4; i++) _home('a', i)], [6, 2]);
    expect(engine.getValidMoves().length, greaterThan(1));
    // Exit with the 6, then the 2 moves that token: one way to play it.
    final move = engine.automaticMove();
    expect(move, isA<ExitToken>());
  });

  test('two tokens on the same square are the same token', () {
    final engine = _engine(
      [
        _at(_green, 'a', 0, 10),
        _at(_green, 'a', 1, 10),
        _home('a', 2),
        _home('a', 3),
      ],
      [4],
    );
    expect(engine.getValidMoves(), hasLength(2));
    expect(engine.automaticMove(), isNotNull);
  });

  test('the last token with two rolls whose order changes nothing', () {
    final engine = _engine(
      [
        _at(_green, 'a', 0, 10),
        _done(_green, 'a', 1),
        _done(_green, 'a', 2),
        _done(_green, 'a', 3),
      ],
      [6, 3],
    );
    expect(engine.getValidMoves(), hasLength(2));
    final move = engine.automaticMove();
    expect(move, isA<MoveToken>());
    engine.executeMove(move!);
    // The rest is one move: the turn plays out to step 19.
    engine.executeMove(engine.automaticMove()!);
    expect(engine.state.players.first.tokens.first.positionInPath, 19);
  });

  test('a real choice is left to the player', () {
    // Two tokens on different squares.
    expect(
      _engine(
        [
          _at(_green, 'a', 0, 10),
          _at(_green, 'a', 1, 20),
          _home('a', 2),
          _home('a', 3),
        ],
        [4],
      ).automaticMove(),
      isNull,
    );

    // A 6: leave home or move the token on the board.
    expect(
      _engine(
        [_at(_green, 'a', 0, 10), for (var i = 1; i < 4; i++) _home('a', i)],
        [6, 1],
      ).automaticMove(),
      isNull,
    );
  });

  test('one token, two rolls, but the order decides a capture', () {
    // Blue sits 2 squares ahead of green's token: 2 first captures it,
    // 6 first jumps past it.
    final victim = _green.positionAt(step: 12, useHomeLane: false);
    final blueStep = _blue.mainLoopPath.indexOf(victim);
    final engine = _engine(
      [
        _at(_green, 'a', 0, 10),
        _done(_green, 'a', 1),
        _done(_green, 'a', 2),
        _done(_green, 'a', 3),
      ],
      [6, 2],
      theirs: [
        LudoToken(
          id: 'b-0',
          playerId: 'b',
          tokenIndex: 0,
          position: victim,
          positionInPath: blueStep,
          state: LudoTokenState.normal,
        ),
        for (var i = 1; i < 4; i++) _home('b', i),
      ],
    );
    expect(engine.automaticMove(), isNull);
  });
}
