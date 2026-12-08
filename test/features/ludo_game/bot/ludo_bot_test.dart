import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/ludo_game/domain/constants/safe_cells.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_game_engine.dart';

import '../presentation/match_screen_harness.dart' show ludoPlayer, pathFor;
import 'bot_arena.dart';

void main() {
  const bot = LudoBot();

  test('eats a piece it can reach instead of a plain move', () {
    final green = pathFor(LudoPlayerColor.green);
    final red = pathFor(LudoPlayerColor.red);
    // A green cell that is not safe and that red also passes.
    late int greenStep;
    late int redStep;
    search:
    for (var s = 14; s < 45; s++) {
      final cell = green.positionAt(step: s, useHomeLane: false);
      if (SafeCells.contains(cell)) continue;
      for (var r = 1; r < 50; r++) {
        if (red.positionAt(step: r, useHomeLane: false) == cell) {
          greenStep = s;
          redStep = r;
          break search;
        }
      }
    }
    final state = LudoGameState.initial(
      players: [
        ludoPlayer(
          'me',
          1,
          LudoPlayerColor.green,
          onLoop: {0: greenStep - 3, 1: 2},
        ),
        ludoPlayer('them', 2, LudoPlayerColor.red, onLoop: {0: redStep}),
      ],
    ).copyWith(isStarted: true);
    final engine = LudoGameEngine(initialState: state)
      ..registerDiceRoll(value: 3, sequence: 1);

    final move = bot.chooseMove(engine.state);
    engine.executeMove(move);

    expect(
      engine.state.record.events.where((e) => e.type == MatchEventType.capture),
      hasLength(1),
    );
  });

  test('always picks one of the legal moves', () {
    for (final mode in GameMode.values) {
      // playMatch throws if a policy returns a move the engine refuses.
      final order = playMatch(
        policies: [botPolicy(), randomPolicy, botPolicy(), randomPolicy],
        mode: mode,
        seed: 3,
      );
      expect(order, hasLength(4));
    }
  });

  group('beats a simple player', () {
    for (final mode in GameMode.values) {
      test(mode.id, () {
        final vsGreedy = winRate(
          hero: botPolicy(),
          villain: greedyPolicy,
          mode: mode,
          games: 200,
          seed: 500,
        );
        final vsRandom = winRate(
          hero: botPolicy(),
          villain: randomPolicy,
          mode: mode,
          // Enough games that Classic (about 93% over 400 games, the
          // most luck-bound mode) never fails on sampling noise.
          games: 120,
          seed: 700,
        );
        expect(vsGreedy, greaterThan(0.62), reason: 'heads-up vs greedy');
        expect(vsRandom, greaterThan(0.85), reason: 'heads-up vs random');
      });
    }
  });

  test('one bot against three simple players wins more than its share', () {
    // Four players: an equal player wins 25% of the time.
    var total = 0.0;
    for (final mode in GameMode.values) {
      final rate = winRate(
        hero: botPolicy(),
        villain: greedyPolicy,
        mode: mode,
        games: 200,
        seed: 5000,
        players: 4,
      );
      expect(rate, greaterThan(0.25), reason: '${mode.id}, 1 of 4');
      total += rate;
    }
    expect(total / GameMode.values.length, greaterThan(0.29));
  });

  test('plays better than its earlier version', () {
    // The weights before the 2026-12-02 tuning.
    const before = BotWeights(wall: 4);
    final earlier = botPolicy(
      const LudoBot(weights: before, headsUpWeights: before),
    );
    var total = 0.0;
    for (final mode in GameMode.values) {
      total += winRate(
        hero: botPolicy(),
        villain: earlier,
        mode: mode,
        games: 150,
        seed: 800,
      );
    }
    expect(total / GameMode.values.length, greaterThan(0.52));
  });

  test('two players left: it switches to its heads-up weights', () {
    const bot = LudoBot();
    final two = LudoGameState.initial(
      players: [
        ludoPlayer('me', 1, LudoPlayerColor.green, onLoop: {0: 5}),
        ludoPlayer('them', 2, LudoPlayerColor.red, onLoop: {0: 5}),
      ],
    );
    expect(identical(bot.weightsFor(two), bot.headsUpWeights), isTrue);
  });

  test('the evaluation prefers being ahead', () {
    final ahead = LudoGameState.initial(
      players: [
        ludoPlayer('me', 1, LudoPlayerColor.green, onLoop: {0: 40}),
        ludoPlayer('them', 2, LudoPlayerColor.red, onLoop: {0: 5}),
      ],
    );
    final behind = LudoGameState.initial(
      players: [
        ludoPlayer('me', 1, LudoPlayerColor.green, onLoop: {0: 5}),
        ludoPlayer('them', 2, LudoPlayerColor.red, onLoop: {0: 40}),
      ],
    );
    expect(bot.evaluate(ahead, 'me'), greaterThan(bot.evaluate(behind, 'me')));
  });
}
