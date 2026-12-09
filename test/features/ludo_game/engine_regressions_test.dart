import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/ludo_game/domain/constants/ludo_paths.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

LudoToken _token(
  String playerId,
  int index, {
  LudoTokenState state = LudoTokenState.initial,
  int step = -1,
  Position position = const Position(row: 0, column: 0),
}) {
  return LudoToken(
    id: '$playerId-token-$index',
    playerId: playerId,
    tokenIndex: index,
    position: position,
    positionInPath: step,
    state: state,
  );
}

LudoToken _onMainLoop(LudoPath path, String playerId, int index, int step) {
  return _token(
    playerId,
    index,
    state: LudoTokenState.normal,
    step: step,
    position: path.positionAt(step: step, useHomeLane: false),
  );
}

LudoPlayer _player(
  String id,
  int seat,
  LudoPlayerColor color,
  List<LudoToken> tokens,
) {
  return LudoPlayer(
    id: id,
    playerId: id,
    name: id,
    color: color,
    seat: seat,
    tokens: tokens,
  );
}

/// Green has a token parked on Main Loop 51 and another token on step 10.
/// Yellow has a token sitting on green's step 14, so 10 + 4 captures it.
LudoGameEngine _parkedOn51Engine() {
  final green = LudoPaths.green;
  final yellow = LudoPaths.yellow;
  final victimCell = green.positionAt(step: 14, useHomeLane: false);
  final yellowStep = yellow.mainLoopPath.indexOf(victimCell);

  return LudoGameEngine(
    initialState: LudoGameState.initial(
      players: [
        _player('a', 1, LudoPlayerColor.green, [
          _onMainLoop(green, 'a', 0, 51),
          _onMainLoop(green, 'a', 1, 10),
          _token('a', 2),
          _token('a', 3),
        ]),
        _player('b', 2, LudoPlayerColor.yellow, [
          _token(
            'b',
            0,
            state: LudoTokenState.normal,
            step: yellowStep,
            position: victimCell,
          ),
          _token('b', 1),
          _token('b', 2),
          _token('b', 3),
        ]),
      ],
    ),
  )..startGame();
}

LudoGameState _freshGame() {
  return LudoGameState.initial(
    players: [
      _player('a', 1, LudoPlayerColor.green, [
        for (var i = 0; i < 4; i++) _token('a', i),
      ]),
      _player('b', 2, LudoPlayerColor.blue, [
        for (var i = 0; i < 4; i++) _token('b', i),
      ]),
    ],
  );
}

/// Rolls [count] times, playing the first legal move after each roll.
List<int> _rolls(LudoGameEngine engine, int count) {
  final values = <int>[];
  for (var i = 0; i < count && !engine.isFinished; i++) {
    engine.rollDice();
    values.add(engine.lastRolledValue!);
    while (engine.state.turnState.phase == TurnPhase.playing) {
      engine.executeMove(engine.getValidMoves().first);
    }
  }
  return values;
}

void main() {
  group('Dice source', () {
    test('the default (secure) dice only roll 1 to 6 and roll every face', () {
      final seen = <int>{};
      for (var game = 0; game < 40; game++) {
        final engine = LudoGameEngine(initialState: _freshGame())..startGame();
        seen.addAll(_rolls(engine, 5));
      }
      expect(seen.every((v) => v >= 1 && v <= 6), isTrue);
      expect(seen, {1, 2, 3, 4, 5, 6});
    });

    test('an injected Random gives repeatable dice for tests', () {
      List<int> play() => _rolls(
        LudoGameEngine(initialState: _freshGame(), random: Random(42))
          ..startGame(),
        20,
      );
      expect(play(), play());
    });
  });

  group('Home lane entry after first capture', () {
    test('token parked on Main Loop 51 continues the loop instead of jumping '
        'into the home lane', () {
      final green = LudoPaths.green;
      final engine = _parkedOn51Engine();

      engine.registerDiceRoll(value: 4, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-1', steps: 4, rollSequence: 1),
      );
      expect(engine.state.players[0].captureCount, greaterThan(0));

      // Capture bonus roll.
      engine.registerDiceRoll(value: 1, sequence: 2);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 1, rollSequence: 2),
      );

      final parked = engine.state.players[0].tokens[0];
      expect(parked.positionInPath, 0);
      expect(parked.position, green.mainLoopPath[0]);
      expect(green.homePath, isNot(contains(parked.position)));
    });

    test('the same token enters the home lane after completing the lap', () {
      final green = LudoPaths.green;
      final engine = LudoGameEngine(
        initialState: LudoGameState.initial(
          players: [
            LudoPlayer(
              id: 'a',
              playerId: 'a',
              name: 'a',
              color: LudoPlayerColor.green,
              seat: 1,
              captureCount: 1,
              tokens: [
                _onMainLoop(green, 'a', 0, 49),
                _token('a', 1),
                _token('a', 2),
                _token('a', 3),
              ],
            ),
            _player('b', 2, LudoPlayerColor.yellow, [
              for (var i = 0; i < 4; i++) _token('b', i),
            ]),
          ],
        ),
      )..startGame();

      engine.registerDiceRoll(value: 3, sequence: 1);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 3, rollSequence: 1),
      );

      final token = engine.state.players[0].tokens[0];
      expect(token.positionInPath, 52);
      expect(token.position, green.homePath[1]);
    });

    test('isParkedOnMainLoopEnd distinguishes Main 51 from Home 51', () {
      final green = LudoPaths.green;
      expect(
        green.isParkedOnMainLoopEnd(step: 51, position: green.mainLoopPath[51]),
        isTrue,
      );
      expect(
        green.isParkedOnMainLoopEnd(step: 51, position: green.homePath[0]),
        isFalse,
      );
      expect(
        green.isParkedOnMainLoopEnd(step: 50, position: green.mainLoopPath[50]),
        isFalse,
      );
    });
  });

  group('Three sixes rule (owner decision 2026-12-08)', () {
    // The turn is cancelled when, right after a roll, the unused rolls end
    // in three sixes. A six already played (in a capture or any move) is
    // out of the hand and no longer counts.

    /// a: token 0 on step 20, token 1 on step [attackerStep]; b's token
    /// on green's step 14, so token 1 captures with 14 - attackerStep.
    LudoGameEngine setup({int attackerStep = 10}) {
      final green = LudoPaths.green;
      final yellow = LudoPaths.yellow;
      final victimCell = green.positionAt(step: 14, useHomeLane: false);
      final yellowStep = yellow.mainLoopPath.indexOf(victimCell);

      return LudoGameEngine(
        initialState: LudoGameState.initial(
          players: [
            _player('a', 1, LudoPlayerColor.green, [
              _onMainLoop(green, 'a', 0, 20),
              _onMainLoop(green, 'a', 1, attackerStep),
              _token('a', 2),
              _token('a', 3),
            ]),
            _player('b', 2, LudoPlayerColor.yellow, [
              _token(
                'b',
                0,
                state: LudoTokenState.normal,
                step: yellowStep,
                position: victimCell,
              ),
              _token('b', 1),
              _token('b', 2),
              _token('b', 3),
            ]),
          ],
        ),
      )..startGame();
    }

    void roll(LudoGameEngine engine, List<int> values) {
      for (final value in values) {
        engine.registerDiceRoll(
          value: value,
          sequence: engine.state.turnState.rolls.length + 1,
        );
      }
    }

    List<int> hand(LudoGameEngine engine) =>
        engine.state.turnState.availableRolls.values;

    test('6,6,3, capture with a 6, bonus 6,6,3: play on with 6,3,6,6,3', () {
      final engine = setup(attackerStep: 8);
      roll(engine, [6, 6, 3]);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-1', steps: 6, rollSequence: 1),
      );
      expect(engine.state.players[0].captureCount, 1);

      roll(engine, [6, 6, 3]);

      expect(engine.currentPlayer.playerId, 'a');
      expect(engine.state.turnState.phase, TurnPhase.playing);
      expect(hand(engine), [6, 3, 6, 6, 3]);

      // Playing the first 3 puts sixes of different rolls side by side
      // (6,6,6,3): that is not three sixes in a row, the turn goes on.
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-0', steps: 3, rollSequence: 3),
      );
      expect(engine.currentPlayer.playerId, 'a');
      expect(hand(engine), [6, 6, 6, 3]);
    });

    test('holding 6,3 after the capture, bonus 6,6,6 cancels the turn', () {
      final engine = setup(attackerStep: 8);
      roll(engine, [6, 6, 3]);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-1', steps: 6, rollSequence: 1),
      );

      roll(engine, [6, 6]);
      expect(engine.currentPlayer.playerId, 'a');
      roll(engine, [6]);

      expect(engine.currentPlayer.playerId, 'b');
      expect(hand(engine), isEmpty);
      // The capture stays.
      expect(engine.state.players[0].tokens[1].positionInPath, 14);
    });

    test('capture with the only 6, bonus 6,6,3: play on', () {
      final engine = setup(attackerStep: 8);
      roll(engine, [6, 2]);
      engine.executeMove(
        const MoveToken(tokenId: 'a-token-1', steps: 6, rollSequence: 1),
      );

      roll(engine, [6, 6, 3]);

      expect(engine.currentPlayer.playerId, 'a');
      expect(hand(engine), [2, 6, 6, 3]);
    });

    test('capture with the 4 while holding 6,6: a bonus 6 cancels', () {
      final engine = setup();
      roll(engine, [6, 6, 4]);
      expect(engine.state.turnState.sixRollCount, 2);

      engine.executeMove(
        const MoveToken(tokenId: 'a-token-1', steps: 4, rollSequence: 3),
      );
      expect(engine.state.players[0].captureCount, greaterThan(0));
      expect(engine.state.turnState.phase, TurnPhase.rolling);
      expect(engine.currentPlayer.playerId, 'a');

      // Hand 6,6 + bonus 6: three unplayed sixes in a row.
      roll(engine, [6]);

      expect(engine.currentPlayer.playerId, 'b');
      expect(engine.state.turnState.sixRollCount, 0);
      expect(hand(engine), isEmpty);
    });

    group('capture with the last 3 while 6,6,6 are in hand', () {
      // a: token 0 on step 18, token 1 on step 8. b has tokens on green's
      // steps 14 (token 1 captures with a 6) and 24 (token 0 captures
      // after 3 + 3).
      LudoGameEngine twoVictims() {
        final green = LudoPaths.green;
        final yellow = LudoPaths.yellow;
        final first = green.positionAt(step: 14, useHomeLane: false);
        final second = green.positionAt(step: 24, useHomeLane: false);
        LudoToken victim(int index, Position cell) => _token(
          'b',
          index,
          state: LudoTokenState.normal,
          step: yellow.mainLoopPath.indexOf(cell),
          position: cell,
        );

        return LudoGameEngine(
          initialState: LudoGameState.initial(
            players: [
              _player('a', 1, LudoPlayerColor.green, [
                _onMainLoop(green, 'a', 0, 18),
                _onMainLoop(green, 'a', 1, 8),
                _token('a', 2),
                _token('a', 3),
              ]),
              _player('b', 2, LudoPlayerColor.yellow, [
                victim(0, first),
                victim(1, second),
                _token('b', 2),
                _token('b', 3),
              ]),
            ],
          ),
        )..startGame();
      }

      /// 6,6,3, capture with a 6, bonus 6,6,3, play a 3, capture with
      /// the other 3: the turn rolls again holding 6,6,6.
      LudoGameEngine reachSixSixSixRolling() {
        final engine = twoVictims();
        roll(engine, [6, 6, 3]);
        engine.executeMove(
          const MoveToken(tokenId: 'a-token-1', steps: 6, rollSequence: 1),
        );
        roll(engine, [6, 6, 3]);
        engine.executeMove(
          const MoveToken(tokenId: 'a-token-0', steps: 3, rollSequence: 3),
        );
        expect(hand(engine), [6, 6, 6, 3]);
        engine.executeMove(
          const MoveToken(tokenId: 'a-token-0', steps: 3, rollSequence: 6),
        );
        return engine;
      }

      test('the turn rolls again with 6,6,6 in hand', () {
        final engine = reachSixSixSixRolling();
        expect(engine.currentPlayer.playerId, 'a');
        expect(engine.state.turnState.phase, TurnPhase.rolling);
        expect(hand(engine), [6, 6, 6]);
      });

      test('a non-six then plays on with the whole hand', () {
        final engine = reachSixSixSixRolling();
        roll(engine, [2]);
        expect(engine.currentPlayer.playerId, 'a');
        expect(engine.state.turnState.phase, TurnPhase.playing);
        expect(hand(engine), [6, 6, 6, 2]);
      });

      test('a six then cancels the turn', () {
        final engine = reachSixSixSixRolling();
        roll(engine, [6]);
        expect(engine.currentPlayer.playerId, 'b');
        expect(hand(engine), isEmpty);
      });
    });

    test('6,6,6 at the start of a turn cancels it', () {
      final engine = setup();
      roll(engine, [6, 6, 6]);
      expect(engine.currentPlayer.playerId, 'b');
    });
  });
}
