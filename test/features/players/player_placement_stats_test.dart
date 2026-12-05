import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/players/domain/entities/player.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'package:ludo_rank/features/players/presentation/pages/players_page.dart';
import 'package:ludo_rank/features/players/presentation/widgets/player_stats_sheet.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';

import '../../helpers/test_app.dart';

void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  PlayerInsightsService insights() => sl<PlayerInsightsService>();

  /// Ali, Mona, Sara, Omar in "كأس" (players finish in the order given):
  ///   m1 [ali, mona, sara, omar]  m2 [mona, ali, sara]
  ///   m3 [sara, mona, ali]        m4 [omar, ali] (newest)
  /// plus, all ignored: a cancelled and a pending match, and a finished
  /// match against the computer. "دوري" has one match: [ali, omar].
  Future<(String, String, String, String, String, String)> seed() async {
    final ali = await app.addPlayer('علي');
    final mona = await app.addPlayer('منى');
    final sara = await app.addPlayer('سارة');
    final omar = await app.addPlayer('عمر');
    final cup = await app.addTournament(
      'كأس',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali, mona, sara, omar],
    );
    final league = await app.addTournament(
      'دوري',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali, omar],
    );
    await sl<BotPlayerRepository>().ensure(1);

    Future<String> finished(String t, List<String> ids, int day) =>
        app.addMatch(
          t,
          playerIds: ids,
          status: MatchStatus.finished,
          updatedAt: DateTime(2026, 2, day),
        );

    await finished(cup, [ali, mona, sara, omar], 1);
    await finished(league, [ali, omar], 2);
    await finished(cup, [mona, ali, sara], 3);
    final m3 = await finished(cup, [sara, mona, ali], 4);
    await finished(cup, [omar, ali], 5);
    await finished(cup, ['bot-1', mona, sara, ali], 6);
    await app.addMatch(
      cup,
      playerIds: [mona, ali],
      status: MatchStatus.cancelled,
      updatedAt: DateTime(2026, 2, 7),
    );
    await app.addMatch(cup, playerIds: [mona, ali]);
    return (ali, mona, sara, omar, cup, m3);
  }

  test('places, last places, losses, average and last match', () async {
    final (ali, _, sara, _, _, _) = await seed();

    final s = await insights().load(ali);
    expect(s.matches, 5);
    // 1st twice (m1, league), 2nd twice (m2, m4), 3rd once (m3).
    expect([1, 2, 3, 4].map(s.placementCount), [2, 2, 1, 0]);
    // Last in m3 (3 of 3) and m4 (2 of 2).
    expect(s.lastPlaces, 2);
    expect(s.losses, 3);
    expect(s.losses, s.matches - s.wins);
    expect(s.withdrawals, 0);
    expect(s.averageRank, closeTo(9 / 5, 1e-9));

    final last = s.lastMatch!;
    expect(last.tournamentName, 'كأس');
    expect([last.rank, last.playersCount, last.points], [2, 2, 1]);
    expect(lastMatchDetail(last), 'المركز 2 من 2 · 1 نقطة');

    final sa = await insights().load(sara);
    // 3rd of 4, 3rd of 3, 1st of 3: last once.
    expect([1, 2, 3, 4].map(sa.placementCount), [1, 0, 2, 0]);
    expect(sa.lastPlaces, 1);
    expect(sa.losses, 2);
  });

  test('the tournament filter narrows every new number', () async {
    final (ali, _, _, omar, cup, _) = await seed();
    final league = (await insights().load(
      ali,
    )).tournaments.firstWhere((t) => t.name == 'دوري').id;

    final inCup = await insights().load(ali, tournamentId: cup);
    expect(inCup.matches, 4);
    expect([1, 2, 3, 4].map(inCup.placementCount), [1, 2, 1, 0]);
    expect(inCup.lastPlaces, 2);
    expect(inCup.losses, 3);
    expect(inCup.averageRank, closeTo(2, 1e-9));
    expect(inCup.lastMatch!.tournamentName, 'كأس');

    final inLeague = await insights().load(omar, tournamentId: league);
    expect(inLeague.matches, 1);
    expect(inLeague.placementCount(2), 1);
    expect(inLeague.lastPlaces, 1);
    expect(inLeague.losses, 1);
    expect(inLeague.lastMatch!.tournamentName, 'دوري');
    expect(inLeague.lastMatch!.points, 1);
  });

  test('withdrawals count only in record matches', () async {
    final (ali, _, _, _, _, m3) = await seed();
    await app.database.customStatement(
      'UPDATE match_players SET withdrawn = 1 WHERE match_id = ? '
      'AND player_id = ?',
      [m3, ali],
    );
    // A withdrawal from the match against the computer does not count.
    await app.database.customStatement(
      'UPDATE match_players SET withdrawn = 1 WHERE player_id = ? AND '
      "match_id IN (SELECT match_id FROM match_players WHERE player_id = 'bot-1')",
      [ali],
    );

    expect((await insights().load(ali)).withdrawals, 1);
  });

  test('a player without matches has no average and no last match', () async {
    final nobody = await app.addPlayer('ندى');
    final s = await insights().load(nobody);
    expect(s.matches, 0);
    expect(s.placements, isEmpty);
    expect([s.lastPlaces, s.losses, s.withdrawals], [0, 0, 0]);
    expect(s.averageRank, isNull);
    expect(s.lastMatch, isNull);
  });

  test('older constructors still get zero defaults', () {
    const s = PlayerInsights(
      matches: 0,
      wins: 0,
      matchesWithCounts: 0,
      captures: 0,
      timesCaptured: 0,
      sixes: 0,
      rolls: 0,
      modes: [],
      opponents: [],
    );
    expect(s.placementCount(1), 0);
    expect([s.lastPlaces, s.losses, s.withdrawals], [0, 0, 0]);
    expect(s.averageRank, isNull);
    expect(s.lastMatch, isNull);
  });

  testWidgets('the stats sheet shows places, average and the last match', (
    tester,
  ) async {
    final (ali, _, _, _, _, _) = await seed();
    await app.pumpPage(tester, const PlayersPage());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('player-stats-$ali')));
    await tester.pumpAndSettle();

    Future<String> valueOf(String key) async {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(key)),
        100,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('player-stats-sheet')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final texts = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(Text),
            ),
          )
          .map((t) => t.data)
          .toList();
      return texts.first!;
    }

    expect(find.text('آخر مباراة: كأس'), findsOneWidget);
    expect(find.text('المركز 2 من 2 · 1 نقطة'), findsOneWidget);
    expect(await valueOf('placement-1'), '2');
    expect(await valueOf('placement-2'), '2');
    expect(await valueOf('placement-3'), '1');
    expect(await valueOf('placement-4'), '0');
    expect(await valueOf('player-average-rank'), '1.8');
    expect(await valueOf('player-last-places'), '2');
    expect(await valueOf('player-losses'), '3');
    expect(await valueOf('player-withdrawals'), '0');
  });

  testWidgets('the sheet shows "—" when the place is not stored', (
    tester,
  ) async {
    final player = Player(
      id: 'p',
      name: 'علي',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerStatsSheet(
            player: player,
            nameOf: (id) => id,
            load: (_) async => const PlayerInsights(
              matches: 1,
              wins: 0,
              matchesWithCounts: 0,
              captures: 0,
              timesCaptured: 0,
              sixes: 0,
              rolls: 0,
              modes: [],
              opponents: [],
              losses: 1,
              lastMatch: LastMatchSummary(
                tournamentName: 'Cup',
                rank: null,
                playersCount: 3,
                points: 0,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('آخر مباراة: Cup'), findsOneWidget);
    expect(find.text('المركز مش متسجل · 0 نقطة'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('player-average-rank')),
        matching: find.text('—'),
      ),
      findsOneWidget,
    );
  });
}
