import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/ludo_match_board.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/ludo_match_player_section.dart';

import 'match_screen_harness.dart';

void main() {
  tearDown(sl.reset);
  for (final n in [2, 3, 4]) {
    testWidgets(
      'the limit chip covers no card and not the board ($n players)',
      (tester) async {
        final harness = MatchScreenHarness();
        const colors = [
          LudoPlayerColor.green,
          LudoPlayerColor.yellow,
          LudoPlayerColor.blue,
          LudoPlayerColor.red,
        ];
        final players = [
          for (var i = 0; i < n; i++) ludoPlayer('p$i', i + 1, colors[i]),
        ];
        await harness.setUp(
          players: players,
          state: LudoGameState.initial(
            players: players,
            limit: const MatchLimit(rounds: 30),
          ).copyWith(isStarted: true),
        );
        await harness.pump(tester);
        await tester.pump();
        final chip = tester.getRect(
          find.byKey(const ValueKey('match-limit-chip')),
        );
        final board = tester.getRect(find.byType(LudoMatchBoard));
        final cards = [
          for (final e in find.byType(LudoMatchPlayerSection).evaluate())
            tester.getRect(find.byWidget(e.widget)),
        ];
        expect(cards.any((c) => c.overlaps(chip)), isFalse);
        expect(board.overlaps(chip), isFalse);
      },
    );
  }
}
