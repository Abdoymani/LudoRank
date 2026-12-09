import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/ludo_game/domain/constants/ludo_paths.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

/// The three-sixes table Abdelrahman confirmed on 2026-12-09 (docs/03,
/// "الزهر والدور"). One test per row, in every game mode, so a change to
/// the sixes rule breaks here first.
///
/// The rule: a turn is cancelled only when a roll that was just made is a
/// six and the unused rolls then end in 6,6,6. A six already played is out
/// of the hand. Playing a non-six from the middle of the hand is not a
/// roll, so it never cancels.
void main() {
  for (final mode in GameMode.values) {
    group('sixes table (${mode.id})', () {
      /// a (green) has token 1 on step 8, token 0 on [a0]; b (yellow) has
      /// tokens on green's steps [victims]. Token 1 captures on 14 with a 6.
      var victimCount = 0;

      LudoGameEngine setup({
        int a0 = 28,
        int a1 = 8,
        List<int> victims = const [14],
      }) {
        victimCount = victims.length;
        final green = LudoPaths.green;
        final yellow = LudoPaths.yellow;
        LudoToken onGreen(int index, int step) => LudoToken(
          id: 'a-token-$index',
          playerId: 'a',
          tokenIndex: index,
          position: green.positionAt(step: step, useHomeLane: false),
          positionInPath: step,
          state: LudoTokenState.normal,
        );
        LudoToken home(String player, int index) => LudoToken(
          id: '$player-token-$index',
          playerId: player,
          tokenIndex: index,
          position: green.startingPosition,
          positionInPath: -1,
          state: LudoTokenState.initial,
        );
        LudoToken victim(int index, int greenStep) {
          final cell = green.positionAt(step: greenStep, useHomeLane: false);
          return LudoToken(
            id: 'b-token-$index',
            playerId: 'b',
            tokenIndex: index,
            position: cell,
            positionInPath: yellow.mainLoopPath.indexOf(cell),
            state: LudoTokenState.normal,
          );
        }

        return LudoGameEngine(
          initialState: LudoGameState.initial(
            rules: mode.rules,
            players: [
              LudoPlayer(
                id: 'a',
                playerId: 'a',
                name: 'a',
                color: LudoPlayerColor.green,
                seat: 1,
                tokens: [
                  onGreen(0, a0),
                  onGreen(1, a1),
                  home('a', 2),
                  home('a', 3),
                ],
              ),
              LudoPlayer(
                id: 'b',
                playerId: 'b',
                name: 'b',
                color: LudoPlayerColor.yellow,
                seat: 2,
                tokens: [
                  for (var i = 0; i < 4; i++)
                    i < victims.length ? victim(i, victims[i]) : home('b', i),
                ],
              ),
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

      /// Plays [steps] with [token], using the first unused roll of that
      /// value.
      void play(LudoGameEngine engine, int token, int steps) {
        final roll = engine.state.turnState.availableRolls.rolls.firstWhere(
          (r) => r.value == steps,
        );
        engine.executeMove(
          MoveToken(
            tokenId: 'a-token-$token',
            steps: steps,
            rollSequence: roll.sequence,
          ),
        );
      }

      List<int> hand(LudoGameEngine engine) =>
          engine.state.turnState.availableRolls.values;

      /// b's tokens sent home so far (captureCount is capped per mode).
      int captures(LudoGameEngine engine) => engine.state.players[1].tokens
          .where(
            (t) =>
                t.tokenIndex < victimCount && t.state == LudoTokenState.initial,
          )
          .length;

      void expectCancelled(LudoGameEngine engine) {
        expect(engine.currentPlayer.playerId, 'b');
        expect(hand(engine), isEmpty);
      }

      void expectPlaying(LudoGameEngine engine, List<int> rolls) {
        expect(engine.currentPlayer.playerId, 'a');
        expect(engine.state.turnState.phase, TurnPhase.playing);
        expect(hand(engine), rolls);
      }

      test('1: 6,6,6 cancels', () {
        final engine = setup();
        roll(engine, [6, 6, 6]);
        expectCancelled(engine);
      });

      test('2: 6,6,5 plays', () {
        final engine = setup();
        roll(engine, [6, 6, 5]);
        expectPlaying(engine, [6, 6, 5]);
      });

      test('3: holding 6,3 after a capture with a 6, bonus 6,6,6 cancels', () {
        final engine = setup();
        roll(engine, [6, 6, 3]);
        play(engine, 1, 6);
        expect(captures(engine), 1);
        roll(engine, [6, 6, 6]);
        expectCancelled(engine);
        // The capture stays.
        expect(engine.state.players[0].tokens[1].positionInPath, 14);
      });

      test('4: holding 6,3 after a capture with a 6, bonus 6,6,3 plays', () {
        final engine = setup();
        roll(engine, [6, 6, 3]);
        play(engine, 1, 6);
        roll(engine, [6, 6, 3]);
        expectPlaying(engine, [6, 3, 6, 6, 3]);
      });

      test('5: capture with the 3 holding 6,6, bonus 6 cancels', () {
        final engine = setup(a1: 11);
        roll(engine, [6, 6, 3]);
        play(engine, 1, 3);
        expect(captures(engine), 1);
        expect(hand(engine), [6, 6]);
        roll(engine, [6]);
        expectCancelled(engine);
      });

      test('6: capture with the 3 holding 6,6, bonus 4 plays 6,6,4', () {
        final engine = setup(a1: 11);
        roll(engine, [6, 6, 3]);
        play(engine, 1, 3);
        roll(engine, [4]);
        expectPlaying(engine, [6, 6, 4]);
      });

      test('7: playing the 3 out of 6,3,6,6,2 does not cancel', () {
        final engine = setup();
        roll(engine, [6, 6, 3]);
        play(engine, 1, 6);
        roll(engine, [6, 6, 2]);
        expect(hand(engine), [6, 3, 6, 6, 2]);
        play(engine, 0, 3);
        expectPlaying(engine, [6, 6, 6, 2]);
      });

      /// 6,6,3, capture with a 6, bonus 6,6,3, play a 3, capture with the
      /// other 3: rolling again with 6,6,6 in hand.
      LudoGameEngine rollingWithSixSixSix() {
        final engine = setup(a0: 18, victims: const [14, 24]);
        roll(engine, [6, 6, 3]);
        play(engine, 1, 6);
        roll(engine, [6, 6, 3]);
        play(engine, 0, 3);
        expect(hand(engine), [6, 6, 6, 3]);
        play(engine, 0, 3);
        expect(captures(engine), 2);
        expect(engine.currentPlayer.playerId, 'a');
        expect(engine.state.turnState.phase, TurnPhase.rolling);
        expect(hand(engine), [6, 6, 6]);
        return engine;
      }

      test('8: 6,6,6 in hand after a capture with the 3, a 5 plays on', () {
        final engine = rollingWithSixSixSix();
        roll(engine, [5]);
        expectPlaying(engine, [6, 6, 6, 5]);
      });

      test('9: 6,6,6 in hand after a capture with the 3, a 6 cancels', () {
        final engine = rollingWithSixSixSix();
        roll(engine, [6]);
        expectCancelled(engine);
      });

      test('10: 6,6,6 left, capture with a 6, bonus 6 cancels', () {
        // 6,3,6,6,2: play the 3 and the 2 (6,6,6 left, not a cancel),
        // capture with a 6 (6,6 left), bonus 6: the hand ends in 6,6,6.
        final engine = setup(victims: const [14, 20]);
        roll(engine, [6, 6, 3]);
        play(engine, 1, 6);
        roll(engine, [6, 6, 2]);
        play(engine, 0, 3);
        play(engine, 0, 2);
        expectPlaying(engine, [6, 6, 6]);
        play(engine, 1, 6);
        expect(captures(engine), 2);
        expect(hand(engine), [6, 6]);
        roll(engine, [6]);
        expectCancelled(engine);
      });

      test('11: a 2 still after the sixes: capture with a 6, bonus 6 '
          'rolls on (6,6,2,6 does not end in three sixes)', () {
        final engine = setup(victims: const [14, 20]);
        roll(engine, [6, 6, 3]);
        play(engine, 1, 6);
        roll(engine, [6, 6, 2]);
        play(engine, 0, 3);
        play(engine, 1, 6);
        expect(hand(engine), [6, 6, 2]);
        roll(engine, [6]);
        expect(engine.currentPlayer.playerId, 'a');
        expect(engine.state.turnState.phase, TurnPhase.rolling);
        expect(hand(engine), [6, 6, 2, 6]);
        roll(engine, [4]);
        expectPlaying(engine, [6, 6, 2, 6, 4]);
      });
    });
  }
}
