import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/ludo_match_board_art.dart';

import 'match_screen_harness.dart';
import 'match_screen_rebuild_test.dart' show RebuildCounter;

void main() {
  tearDown(sl.reset);
  for (final limit in const [
    MatchLimit.none,
    MatchLimit(rounds: 30),
    MatchLimit(minutes: 15),
  ]) {
    testWidgets(
      'the only move plays by itself with limit $limit, even when the play clock ticks while it waits',
      (tester) async {
        final harness = MatchScreenHarness(
          autoMoveDelay: const Duration(milliseconds: 450),
          diceAnimationDuration: const Duration(milliseconds: 600),
        );
        final players = [
          ludoPlayer('a', 1, LudoPlayerColor.green, onLoop: {0: 5}),
          ludoPlayer('b', 2, LudoPlayerColor.red),
        ];
        await harness.setUp(
          players: players,
          dice: [3, 2, 4, 1],
          state: LudoGameState.initial(
            players: players,
            limit: limit,
          ).copyWith(isStarted: true),
        );
        await harness.pump(tester, pulse: true);
        await tester.pump(const Duration(milliseconds: 700));
        final counter = RebuildCounter()..start();
        // The roll lands 700ms after the clock started: its first tick falls
        // inside the wait before the automatic move.
        await harness.roll(tester);
        var walkedAt = -1;
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          final hidden = tester
              .widget<LudoMatchBoardArt>(find.byType(LudoMatchBoardArt))
              .hiddenTokenIds;
          if (hidden.isNotEmpty && walkedAt < 0) walkedAt = i * 50;
        }
        counter.stop();
        expect(walkedAt, greaterThanOrEqualTo(0), reason: 'automatic move');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      },
    );
  }
}
