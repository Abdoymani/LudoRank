import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/database/database.dart'
    show MatchPlayerStatsCompanion;
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'package:ludo_rank/features/players/presentation/pages/players_page.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/honours_service.dart';

import '../helpers/test_app.dart';

void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  late String ali, mona, sara, t1, t2;

  /// Two finished tournaments: علي wins the first, منى the second (and
  /// the last 4 matches in a row). A running one where the computer wins.
  Future<void> seed() async {
    ali = await app.addPlayer('علي');
    mona = await app.addPlayer('منى');
    sara = await app.addPlayer('سارة');
    await sl<BotPlayerRepository>().ensure(1);
    final everyone = [ali, mona, sara];
    t1 = await app.addTournament(
      'كأس الشتاء',
      status: TournamentStatus.finished,
      createdAt: DateTime(2026),
      playerIds: everyone,
    );
    t2 = await app.addTournament(
      'كأس الربيع',
      status: TournamentStatus.finished,
      createdAt: DateTime(2026, 2),
      playerIds: everyone,
    );
    final t3 = await app.addTournament(
      'دوري',
      status: TournamentStatus.running,
      createdAt: DateTime(2026, 3),
      playerIds: everyone,
    );
    var day = 0;
    Future<String> play(String t, List<String> order) => app.addMatch(
      t,
      playerIds: order,
      status: MatchStatus.finished,
      updatedAt: DateTime(2026, 1, 1 + day++),
    );
    final m1 = await play(t1, [ali, mona, sara]);
    await play(t1, [ali, sara, mona]);
    await play(t1, [mona, ali]);
    await play(t2, [mona, ali, sara]);
    await play(t2, [mona, sara, ali]);
    await play(t2, [mona, ali]);
    final m7 = await play(t3, ['bot-1', sara]);
    for (final (match, player, captures) in [
      (m1, ali, 5),
      (m1, mona, 2),
      (m7, 'bot-1', 9),
    ]) {
      await app.database
          .into(app.database.matchPlayerStats)
          .insert(
            MatchPlayerStatsCompanion.insert(
              matchId: match,
              playerId: player,
              captures: Value(captures),
            ),
          );
    }
  }

  test('champions follow the standings of finished tournaments', () async {
    await seed();
    final titles = await sl<HonoursService>().titles();
    expect(
      {for (final t in titles) t.tournamentName: t.championIds},
      {
        'كأس الشتاء': [ali],
        'كأس الربيع': [mona],
      },
    );
  });

  test('a win against the computer does not decide the champion', () async {
    final a = await app.addPlayer('أحمد');
    final b = await app.addPlayer('بسمة');
    final c = await app.addPlayer('كريم');
    await sl<BotPlayerRepository>().ensure(1);
    final t = await app.addTournament(
      'كأس الكمبيوتر',
      status: TournamentStatus.finished,
      createdAt: DateTime(2026),
      playerIds: [a, b, c],
    );
    // أحمد: 2 points from beating the computer. بسمة: 2 points from a
    // real win over كريم. Level on points; only بسمة's win counts.
    await app.addMatch(
      t,
      playerIds: [a, 'bot-1'],
      status: MatchStatus.finished,
    );
    await app.addMatch(t, playerIds: [b, c], status: MatchStatus.finished);

    final titles = await sl<HonoursService>().titles();
    expect(titles.single.championIds, [b]);
  });

  test('the honours board leaves the computer out', () async {
    await seed();
    final board = await sl<HonoursService>().board();
    expect(board.mostTitles.map((e) => e.playerId).toSet(), {ali, mona});
    expect(board.bestWinRate.map((e) => (e.playerId, e.value)), [
      (mona, 67),
      (ali, 33),
    ]);
    expect(board.bestWinRate.first.detail, '4 من 6');
    expect(board.mostCaptures.map((e) => (e.playerId, e.value)), [
      (ali, 5),
      (mona, 2),
    ]);
    expect(board.longestStreak.map((e) => (e.playerId, e.value)), [
      (mona, 4),
      (ali, 2),
    ]);
  });

  test('profile: trophies, streak, nemesis, one tournament', () async {
    await seed();
    final service = sl<PlayerInsightsService>();

    final all = await service.load(ali);
    expect(all.titles, ['كأس الشتاء']);
    expect([all.streak.current, all.streak.best], [0, 2]);
    expect(all.nemesis?.opponentId, mona);
    expect([all.nemesis!.ahead, all.nemesis!.behind], [2, 4]);
    expect(all.tournaments.map((t) => t.id), [t2, t1]);

    final winter = await service.load(ali, tournamentId: t1);
    expect(winter.matches, 3);
    expect(winter.titles, ['كأس الشتاء']);
    expect(winter.nemesis, isNull, reason: 'ahead of منى 2-1 there');

    final spring = await service.load(ali, tournamentId: t2);
    expect(spring.titles, isEmpty);
    expect(spring.matches, 3);
    expect(spring.wins, 0);

    final monaAll = await service.load(mona);
    expect([monaAll.streak.current, monaAll.streak.best], [4, 4]);
  });

  test('matches against the computer are left out of records', () async {
    await seed();
    // منى loses three times to the computer in a finished tournament.
    final t4 = await app.addTournament(
      'تجربة',
      status: TournamentStatus.finished,
      createdAt: DateTime(2026, 4),
      playerIds: [mona],
    );
    for (var i = 0; i < 3; i++) {
      await app.addMatch(
        t4,
        playerIds: ['bot-1', mona],
        status: MatchStatus.finished,
        updatedAt: DateTime(2026, 5, 1 + i),
      );
    }

    final monaAll = await sl<PlayerInsightsService>().load(mona);
    expect(monaAll.matches, 6);
    expect(
      monaAll.opponents.map((o) => o.opponentId),
      isNot(contains('bot-1')),
    );
    expect(monaAll.nemesis?.opponentId, isNot('bot-1'));
    // The losses to the computer do not break her run of wins.
    expect([monaAll.streak.current, monaAll.streak.best], [4, 4]);

    final board = await sl<HonoursService>().board();
    expect(board.bestWinRate.first.detail, '4 من 6');
    expect(board.longestStreak.first.value, 4);
  });

  test('a win streak counts first places in a row', () {
    final s = WinStreak.of([true, true, false, true, true, true, false, true]);
    expect([s.current, s.best], [1, 3]);
  });

  testWidgets('the home page shows the honours board', (tester) async {
    await seed();
    await app.pump(tester);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('honours-streak')),
      200,
    );
    expect(find.text('لوحة الشرف'), findsOneWidget);
    expect(find.text('منى · 4 ورا بعض'), findsOneWidget);
    expect(find.text('منى · 67% (4 من 6)'), findsOneWidget);
    expect(find.textContaining('الكمبيوتر'), findsNothing);
  });

  testWidgets('the profile shows trophies and nemesis, and filters', (
    tester,
  ) async {
    await seed();
    await app.pumpPage(tester, const PlayersPage());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('player-stats-$ali')));
    await tester.pumpAndSettle();

    expect(find.text('بطل بطولة واحدة'), findsOneWidget);
    expect(find.text('كأس الشتاء'), findsOneWidget);
    expect(find.text('خصمه اللدود: منى'), findsOneWidget);
    expect(find.text('6 مباريات · 2 فوز · نسبة الفوز 33%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('player-stats-tournament')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كأس الربيع').last);
    await tester.pumpAndSettle();

    expect(find.text('3 مباريات · 0 فوز · نسبة الفوز 0%'), findsOneWidget);
    expect(find.text('لسه ماكسبش بطولة'), findsOneWidget);
  });
}
