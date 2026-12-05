import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/matches/domain/services/seat_draw.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/seat_order_dialog.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/features/players/domain/repositories/player_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';

import '../../../../helpers/test_app.dart';

void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  late String tournamentId;
  late Map<String, String> names; // id -> name

  Future<void> seed() async {
    names = {};
    for (final name in ['علي', 'منى', 'سارة', 'كريم']) {
      names[await app.addPlayer(name)] = name;
    }
    tournamentId = await app.addTournament(
      'كأس الشتاء',
      status: TournamentStatus.running,
      createdAt: DateTime(2026, 5, 1),
      playerIds: names.keys.toList(),
    );
  }

  /// Unticks the players filled in when the count was chosen.
  Future<void> clearPicks(WidgetTester tester) async {
    while (true) {
      final ticked = find.byWidgetPredicate(
        (w) => w is CheckboxListTile && w.value == true,
      );
      if (ticked.evaluate().isEmpty) return;
      await tester.ensureVisible(ticked.first);
      await tester.pumpAndSettle();
      await tester.tap(ticked.first);
      await tester.pump();
    }
  }

  /// Picks 3 players (علي, منى, سارة in that order).
  Future<List<String>> pickThree(WidgetTester tester) async {
    await tester.tap(find.text('3 لاعبين'));
    await tester.pumpAndSettle();
    await clearPicks(tester);
    final picked = names.keys.take(3).toList();
    for (final id in picked) {
      await tester.ensureVisible(find.text(names[id]!));
      await tester.pumpAndSettle();
      await tester.tap(find.text(names[id]!));
      await tester.pump();
    }
    return picked;
  }

  /// Names in the seat-order dialog, seat 1 first.
  List<String> dialogOrder(WidgetTester tester) {
    final dialog = find.byType(SeatOrderDialog);
    return [
      for (final name in names.values)
        if (find
            .descendant(of: dialog, matching: find.text(name))
            .evaluate()
            .isNotEmpty)
          name,
    ]..sort((a, b) {
      double y(String name) => tester
          .getTopLeft(find.descendant(of: dialog, matching: find.text(name)))
          .dy;
      return y(a).compareTo(y(b));
    });
  }

  Future<List<String>> storedSeatOrder() async {
    final match = (await sl<MatchRepository>().getTournamentMatches(
      tournamentId,
    )).single;
    final players = await sl<MatchPlayerRepository>().getMatchPlayers(match.id);
    players.sort((a, b) => a.seat.compareTo(b.seat));
    return [for (final player in players) names[player.playerId]!];
  }

  Future<int> storedStartingSeat() async {
    final match = (await sl<MatchRepository>().getTournamentMatches(
      tournamentId,
    )).single;
    return match.startingSeat;
  }

  testWidgets('draw is on by default: seats are drawn, shown, then saved', (
    tester,
  ) async {
    await seed();
    await app.pumpPage(
      tester,
      CreateMatchPage(tournamentId: tournamentId, random: Random(5)),
    );
    await tester.pumpAndSettle();

    final picked = await pickThree(tester);
    // While drawing, the list does not promise seats.
    expect(find.textContaining('المقعد بالقرعة'), findsNWidgets(3));

    final expected = Random(5);
    final firstDraw = drawSeats(picked, expected);
    final secondDraw = drawSeats(picked, expected);
    // The seed gives two different draws, so the test sees the redraw.
    expect(secondDraw, isNot(firstDraw));

    await tester.ensureVisible(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();

    expect(find.text('نتيجة القرعة'), findsOneWidget);
    expect(dialogOrder(tester), [for (final id in firstDraw) names[id]]);
    expect(find.text('أخضر'), findsOneWidget);
    // Seat 1 (green) starts unless another seat is picked.
    expect(find.text('بيبدأ'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('seat-row-1')),
        matching: find.text('بيبدأ'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('قرعة تاني'));
    await tester.pumpAndSettle();
    expect(dialogOrder(tester), [for (final id in secondDraw) names[id]]);

    await tester.tap(find.text('ابدأ المباراة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(MatchGamePage), findsOneWidget);
    expect(await storedSeatOrder(), [for (final id in secondDraw) names[id]]);
    expect(await storedStartingSeat(), 1);
  });

  Future<void> openSeatOrder(WidgetTester tester) async {
    await tester.tap(find.text('ترتيب يدوي'));
    await tester.pumpAndSettle();
    await pickThree(tester);
    await tester.ensureVisible(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
  }

  Future<void> startMatch(WidgetTester tester) async {
    await tester.tap(find.text('ابدأ المباراة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  bool startsOn(int seat) => find
      .descendant(
        of: find.byKey(ValueKey('seat-row-$seat')),
        matching: find.text('بيبدأ'),
      )
      .evaluate()
      .isNotEmpty;

  testWidgets('tapping a seat makes it start first', (tester) async {
    await seed();
    await app.pumpPage(
      tester,
      CreateMatchPage(tournamentId: tournamentId, random: Random(5)),
    );
    await tester.pumpAndSettle();
    await openSeatOrder(tester);

    expect(startsOn(1), isTrue);
    await tester.tap(find.byKey(const ValueKey('seat-row-3')));
    await tester.pumpAndSettle();
    expect(startsOn(1), isFalse);
    expect(startsOn(3), isTrue);
    expect(find.text('بيبدأ'), findsOneWidget);

    await startMatch(tester);

    expect(await storedSeatOrder(), ['علي', 'منى', 'سارة']);
    expect(await storedStartingSeat(), 3);
  });

  testWidgets('random starter: drawn once, shown, and saved', (tester) async {
    await seed();
    await app.pumpPage(
      tester,
      CreateMatchPage(tournamentId: tournamentId, random: Random(8)),
    );
    await tester.pumpAndSettle();
    await openSeatOrder(tester);

    // Manual order draws no seats, so this is the dialog's first draw.
    final expected = drawStartingSeat(3, Random(8));

    await tester.tap(find.byKey(const ValueKey('starter-random')));
    await tester.pump(const Duration(milliseconds: 100));
    // While the badge spins nothing can be confirmed.
    final start = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'ابدأ المباراة'),
    );
    expect(start.onPressed, isNull);

    await tester.pumpAndSettle();
    expect(startsOn(expected), isTrue);
    expect(find.text('بيبدأ'), findsOneWidget);

    await startMatch(tester);
    expect(await storedStartingSeat(), expected);
  });

  testWidgets('manual order keeps the pick order', (tester) async {
    await seed();
    await app.pumpPage(
      tester,
      CreateMatchPage(tournamentId: tournamentId, random: Random(5)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('ترتيب يدوي'));
    await tester.pumpAndSettle();
    await pickThree(tester);
    expect(find.textContaining('المقعد: 1'), findsOneWidget);

    await tester.ensureVisible(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();

    expect(find.text('ترتيب المقاعد'), findsNWidgets(2));
    expect(find.text('قرعة تاني'), findsNothing);
    expect(dialogOrder(tester), ['علي', 'منى', 'سارة']);

    await tester.tap(find.text('ابدأ المباراة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(await storedSeatOrder(), ['علي', 'منى', 'سارة']);
  });

  testWidgets('going back from the seat order creates nothing', (tester) async {
    await seed();
    await app.pumpPage(tester, CreateMatchPage(tournamentId: tournamentId));
    await tester.pumpAndSettle();

    await pickThree(tester);
    await tester.ensureVisible(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رجوع'));
    await tester.pumpAndSettle();

    expect(find.byType(SeatOrderDialog), findsNothing);
    expect(
      await sl<MatchRepository>().getTournamentMatches(tournamentId),
      isEmpty,
    );
  });

  testWidgets('the players who played least come first and are marked', (
    tester,
  ) async {
    await seed();
    final ids = names.keys.toList(); // علي منى سارة كريم
    await app.addMatch(
      tournamentId,
      playerIds: [ids[0], ids[1]],
      status: MatchStatus.finished,
    );
    await app.addMatch(
      tournamentId,
      playerIds: [ids[0], ids[2]],
      status: MatchStatus.finished,
    );
    await app.pumpPage(tester, CreateMatchPage(tournamentId: tournamentId));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 لاعبين'));
    await tester.pumpAndSettle();
    // Choosing the count fills the seats with the least-played players.
    expect(find.text('2/2'), findsOneWidget);
    expect(
      [
        for (final t in tester.widgetList<CheckboxListTile>(
          find.byType(CheckboxListTile),
        ))
          t.value,
      ],
      [true, true, false, false],
    );
    await clearPicks(tester);

    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    // كريم (0) above منى and سارة (1) above علي (2).
    expect(y('كريم'), lessThan(y('منى')));
    expect(y('منى'), lessThan(y('سارة')));
    expect(y('سارة'), lessThan(y('علي')));
    expect(find.text('⏳ لعب 0 مباراة'), findsOneWidget);
    expect(find.text('لعب 2 مباراة'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('quick-pick-players')));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    final tiles = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .toList();
    expect([for (final t in tiles) t.value], [true, true, false, false]);
  });

  testWidgets('"select all" when the tournament has exactly enough', (
    tester,
  ) async {
    await seed();
    await app.pumpPage(tester, CreateMatchPage(tournamentId: tournamentId));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4 لاعبين'));
    await tester.pumpAndSettle();
    // Everyone is picked as soon as the count is chosen.
    expect(find.text('4/4'), findsOneWidget);
    await clearPicks(tester);
    expect(find.text('0/4'), findsOneWidget);
    expect(find.text('اختار الكل'), findsOneWidget);
    await tester.tap(find.text('اختار الكل'));
    await tester.pumpAndSettle();
    expect(find.text('4/4'), findsOneWidget);
  });

  testWidgets('a rematch starts with the same players, mode and limit', (
    tester,
  ) async {
    await seed();
    final ids = names.keys.toList();
    final old = await app.addMatch(
      tournamentId,
      playerIds: [ids[2], ids[0], ids[3]],
      status: MatchStatus.finished,
    );
    final setup = (await MatchSetup.ofMatch(old))!;
    expect(setup.playerIds, [ids[2], ids[0], ids[3]]);

    await app.pumpPage(
      tester,
      CreateMatchPage(tournamentId: tournamentId, initial: setup),
    );
    await tester.pumpAndSettle();
    expect(find.text('3/3'), findsOneWidget);
    await tester.ensureVisible(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    expect(find.byType(SeatOrderDialog), findsOneWidget);
  });

  testWidgets('a rematch of an old match with both limits keeps its rounds', (
    tester,
  ) async {
    await seed();
    final ids = names.keys.toList();
    final old = await app.addMatch(
      tournamentId,
      playerIds: [ids[0], ids[1]],
      status: MatchStatus.finished,
    );
    // Before one-limit-per-match, a match could hold rounds and minutes.
    await app.database.customStatement(
      'UPDATE matches SET limit_rounds = 12, limit_minutes = 30 WHERE id = ?',
      [old],
    );

    final setup = (await MatchSetup.ofMatch(old))!;
    expect(setup.limit.rounds, 12);
    expect(setup.limit.minutes, isNull);
    expect(setup.limit.isSingle, isTrue);
  });

  testWidgets('a computer player fills a seat and stays out of the lists', (
    tester,
  ) async {
    await seed();
    await app.pumpPage(tester, CreateMatchPage(tournamentId: tournamentId));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 لاعبين'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('bot-count-plus')));
    await tester.tap(find.byKey(const ValueKey('bot-count-plus')));
    await tester.pumpAndSettle();
    expect(find.text('اختار 2 لاعبين'), findsOneWidget);
    // Adding the computer left the two least-played players picked.
    expect(find.text('2/2'), findsOneWidget);
    await clearPicks(tester);

    final ids = names.keys.take(2).toList();
    for (final id in ids) {
      await tester.ensureVisible(find.text(names[id]!));
      await tester.pumpAndSettle();
      await tester.tap(find.text(names[id]!));
      await tester.pump();
    }
    await tester.ensureVisible(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المباراة'));
    await tester.pumpAndSettle();
    expect(find.byType(SeatOrderDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SeatOrderDialog),
        matching: find.text(BotPlayers.nameOf(1)),
      ),
      findsOneWidget,
    );
    await tester.runAsync(() async {
      final players = await sl<PlayerRepository>().getAllPlayers();
      expect(players.map((p) => p.id), isNot(contains('bot-1')));
    });
  });
}
