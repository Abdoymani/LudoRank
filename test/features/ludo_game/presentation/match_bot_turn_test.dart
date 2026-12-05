import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/services/ludo_bot.dart';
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

  testWidgets('a computer whose brain fails still plays a legal move', (
    tester,
  ) async {
    await harness.setUp(
      players: [
        // Two pieces out, so there is a real choice to make.
        ludoPlayer(
          'bot-1',
          1,
          LudoPlayerColor.green,
          onLoop: const {0: 5, 1: 20},
        ),
        ludoPlayer('a', 2, LudoPlayerColor.red),
      ],
      dice: [3],
    );
    await harness.pump(tester);
    harness.provider!.bot = const _BrokenBot();

    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 400));
      if (harness.engine.state.currentPlayer.playerId == 'a') break;
    }

    expect(harness.engine.state.currentPlayer.playerId, 'a');
    final steps = harness.engine.state.players.first.tokens
        .map((t) => t.positionInPath)
        .toList();
    expect(steps.take(2).toSet(), anyOf({8, 20}, {5, 23}));
    await tester.pumpAndSettle();
  });
}

class _BrokenBot extends LudoBot {
  const _BrokenBot();

  @override
  MoveOption chooseMove(LudoGameState state) => throw StateError('broken');
}
