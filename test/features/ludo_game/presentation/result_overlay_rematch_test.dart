import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/ludo_game/domain/models/game_result.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/ludo_game_result_overlay.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/by_progress_badge.dart';

void main() {
  MatchPlayer player(String id, int seat, int rank, int points) => MatchPlayer(
    id: 'mp-$id',
    matchId: 'm',
    playerId: id,
    seat: seat,
    rank: rank,
    points: points,
    finished: true,
  );

  Future<void> pump(
    WidgetTester tester, {
    required bool saved,
    VoidCallback? onRematch,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: LudoGameResultOverlay(
          players: [player('a', 1, 1, 3), player('b', 2, 2, 1)],
          playerNames: const {'a': 'علي', 'b': 'منى'},
          isSaved: saved,
          isLoading: false,
          onRetry: () {},
          onClose: () {},
          onRematch: onRematch,
          endedByLimit: true,
          lengthLabel: '30 دورة · 61 دور',
          gameResult: const GameResult(
            isFinished: true,
            players: [
              GamePlayerResult(playerId: 'a', rank: 1, finished: true),
              GamePlayerResult(playerId: 'b', rank: 2, finished: false),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('"same players again" once the result is saved', (
    tester,
  ) async {
    var asked = 0;
    await pump(tester, saved: true, onRematch: () => asked++);
    await tester.pumpAndSettle();

    expect(find.text('المدة: 30 دورة · 61 دور'), findsOneWidget);
    // Only منى was ranked by progress.
    expect(find.byType(ByProgressBadge), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('result-rematch')));
    expect(asked, 1);
  });

  testWidgets('no rematch before the result is saved', (tester) async {
    await pump(tester, saved: false, onRematch: () {});
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('result-rematch')), findsNothing);
  });
}
