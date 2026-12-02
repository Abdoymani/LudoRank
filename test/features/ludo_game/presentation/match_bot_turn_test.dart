import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';

import 'match_screen_harness.dart';

/// A computer player rolls and moves by itself; people can't play for it.
void main() {
  late MatchScreenHarness harness;

  setUp(() => harness = MatchScreenHarness());
  tearDown(() => sl.reset());

  testWidgets('the computer plays its whole turn by itself', (tester) async {
    await harness.setUp(
      players: [
        ludoPlayer('bot-1', 1, LudoPlayerColor.green),
        ludoPlayer('a', 2, LudoPlayerColor.red),
      ],
      dice: [6, 3],
    );
    await harness.pump(tester);

    expect(harness.provider!.isBotTurn, isTrue);
    expect(find.text('الكمبيوتر بيلعب'), findsWidgets);

    // A tap on the roll button does nothing while the computer plays.
    expect(harness.provider!.canRollDice, isFalse);

    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 400));
      if (harness.engine.state.currentPlayer.playerId == 'a') break;
    }

    expect(harness.engine.state.currentPlayer.playerId, 'a');
    expect(harness.engine.state.turnState.phase, TurnPhase.rolling);
    final moved = harness.engine.state.players.first.tokens
        .where((t) => t.positionInPath >= 0)
        .toList();
    expect(moved, hasLength(1));
    expect(moved.single.positionInPath, 3);
    expect(harness.provider!.isBotTurn, isFalse);
    await tester.pumpAndSettle();
  });
}
