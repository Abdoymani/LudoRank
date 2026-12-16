import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/ludo_game/domain/constants/safe_cells.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/capture_resolver.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/move_generator.dart';
import 'package:ludo_rank/features/matches/domain/entities/seat_colors.dart';

import '../../../helpers/seeded_random.dart';

/// MoveGenerator and CaptureResolver used on their own, on any state.
void main() {
  test('no moves outside the playing phase', () {
    final state = _game(GameMode.fast, 0).state;
    expect(state.turnState.phase, TurnPhase.rolling);
    expect(MoveGenerator(state).validMoves(), isEmpty);
    expect(MoveGenerator(_initial(GameMode.fast, 0)).validMoves(), isEmpty);
  });

  for (final mode in GameMode.values) {
    test('${mode.id}: the moves, landings and captures the engine makes', () {
      var captures = 0;
      for (var seed = 0; seed < 40; seed++) {
        final engine = _game(mode, seed);
        final choice = SeededRandom(seed);
        while (!engine.isFinished) {
          if (engine.state.turnState.phase == TurnPhase.rolling) {
            engine.rollDice();
            continue;
          }
          final before = engine.state;
          final generator = MoveGenerator(before);
          final moves = generator.validMoves();
          expect(moves.map(_key), engine.getValidMoves().map(_key));

          final move = moves[choice.nextInt(moves.length)];
          final player = before.currentPlayer;
          final landing = engine.getMoveDestination(move)!;

          final outcome = move is MoveToken
              ? CaptureResolver(before).captureAt(
                  attackerPlayerId: player.playerId,
                  destination: landing,
                )
              : null;
          // Neither one changes the state it is given.
          expect(engine.state, same(before));

          engine.executeMove(move);
          if (outcome != null) {
            captures++;
            expect(outcome.before, before.players[outcome.playerIndex]);
            final after = engine.state.players[outcome.playerIndex];
            expect(after.captureCount, outcome.after.captureCount);
            expect(after.tokens, outcome.after.tokens);
            expect(
              outcome.after.tokens.where((t) => t.isInitial).length,
              outcome.before.tokens.where((t) => t.isInitial).length + 1,
            );
          }
        }
      }
      expect(captures, greaterThan(20), reason: 'games with captures');
    });
  }

  group('blocks', () {
    final state = _initial(GameMode.fast, 0);
    final me = state.players[0];
    final other = state.players[1];
    const cell = Position(row: 6, column: 3);
    const star = Position(row: 9, column: 3);

    LudoGameState withTokens(Map<LudoPlayer, List<Position>> at) =>
        state.copyWith(
          players: [
            for (final p in state.players)
              p.copyWith(
                tokens: [
                  for (final (i, t) in p.tokens.indexed)
                    i < (at[p]?.length ?? 0)
                        ? t.copyWith(
                            position: at[p]![i],
                            positionInPath: 5,
                            state: LudoTokenState.normal,
                          )
                        : t,
                ],
              ),
          ],
        );

    test('two own or two enemy tokens block; one does not', () {
      bool blocked(LudoGameState s, Position at) => MoveGenerator(
        s,
      ).isBlockedDestination(player: me, destination: at, isHomeLane: false);

      expect(
        blocked(
          withTokens({
            me: [cell, cell],
          }),
          cell,
        ),
        isTrue,
      );
      expect(
        blocked(
          withTokens({
            other: [cell, cell],
          }),
          cell,
        ),
        isTrue,
      );
      expect(
        blocked(
          withTokens({
            other: [cell],
          }),
          cell,
        ),
        isFalse,
      );
    });

    test('a star and the home lane are never blocked', () {
      expect(SafeCells.contains(star), isTrue);
      final s = withTokens({
        other: [star, star],
      });
      expect(
        MoveGenerator(s).isBlockedDestination(
          player: me,
          destination: star,
          isHomeLane: false,
        ),
        isFalse,
      );
      expect(
        MoveGenerator(
          withTokens({
            other: [cell, cell],
          }),
        ).isBlockedDestination(player: me, destination: cell, isHomeLane: true),
        isFalse,
      );
    });

    test('nothing is captured on a star', () {
      final s = withTokens({
        other: [star],
      });
      expect(
        CaptureResolver(
          s,
        ).captureAt(attackerPlayerId: me.playerId, destination: star),
        isNull,
      );
      final open = withTokens({
        other: [cell],
      });
      final outcome = CaptureResolver(
        open,
      ).captureAt(attackerPlayerId: me.playerId, destination: cell);
      expect(outcome?.before.playerId, other.playerId);
      expect(outcome?.after.tokens.first.isInitial, isTrue);
    });
  });
}

String _key(MoveOption move) => switch (move) {
  MoveToken() => 'move ${move.tokenId} ${move.steps} #${move.rollSequence}',
  ExitToken() => 'exit ${move.tokenId} #${move.rollSequence}',
};

LudoGameState _initial(GameMode mode, int seed) {
  final count = 2 + seed % 3;
  final colors = SeatColors.choices(count).first;
  return LudoGameState.initial(
    players: [
      for (var i = 0; i < count; i++)
        LudoPlayer(
          id: 'p$i',
          playerId: 'p$i',
          name: 'p$i',
          color: colors[i],
          seat: i + 1,
          tokens: List.generate(
            4,
            (t) => LudoToken(
              id: 'p$i-token-$t',
              playerId: 'p$i',
              tokenIndex: t,
              position: const Position(row: 0, column: 0),
              positionInPath: -1,
              state: LudoTokenState.initial,
            ),
          ),
        ),
    ],
    rules: mode.rules,
  );
}

LudoGameEngine _game(GameMode mode, int seed) => LudoGameEngine(
  initialState: _initial(mode, seed),
  random: SeededRandom(seed * 3 + 7),
)..startGame();
