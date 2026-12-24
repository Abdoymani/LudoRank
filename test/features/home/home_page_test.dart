import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';

import 'package:ludo_rank/features/home/presentation/pages/all_matches_page.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/presentation/pages/tournament_matches_page.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/presentation/pages/tournament_details_page.dart';

import '../../helpers/test_app.dart';

void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  late String ali;
  late String mona;
  late String winterCup;

  Future<void> seed({bool withPausedMatch = true}) async {
    ali = await app.addPlayer('علي');
    mona = await app.addPlayer('منى');
    await app.addTournament(
      'بطولة الصيف',
      status: TournamentStatus.finished,
      createdAt: DateTime(2026, 4, 1),
    );
    winterCup = await app.addTournament(
      'كأس الشتاء',
      status: TournamentStatus.running,
      createdAt: DateTime(2026, 5, 1),
      playerIds: [ali, mona],
    );
    await app.addMatch(
      winterCup,
      playerIds: [ali, mona],
      status: MatchStatus.finished,
      updatedAt: DateTime(2026, 5, 3),
    );
    await app.addMatch(
      winterCup,
      playerIds: [mona, ali],
      status: withPausedMatch ? MatchStatus.playing : MatchStatus.pending,
      updatedAt: DateTime(2026, 5, 2),
    );
  }

  testWidgets('an empty app offers to create the first tournament', (
    tester,
  ) async {
    await app.pump(tester);
    await tester.pumpAndSettle();

    expect(find.text('لسه مفيش بطولات.'), findsOneWidget);
    expect(find.text('كمّل آخر مباراة'), findsNothing);

    await tester.tap(find.text('إنشاء بطولة جديدة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'دوري الجمعة');
    await tester.tap(find.text('إنشاء'));
    await tester.pumpAndSettle();

    // The new tournament opens right away.
    expect(find.byType(TournamentDetailsPage), findsOneWidget);

    // Back home, it is the last tournament.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('دوري الجمعة'), findsOneWidget);
    expect(find.text('مسودة'), findsOneWidget);
  });

  testWidgets('the modes card shows every mode name whole on a small phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await app.pump(tester);
    await tester.pumpAndSettle();

    for (final mode in GameMode.values) {
      final name = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text(mode.name),
          matching: find.byType(RichText),
        ),
      );
      expect(name.didExceedMaxLines, isFalse, reason: mode.name);
    }
  });

  testWidgets('shows the last tournament with its counts and opens it', (
    tester,
  ) async {
    await seed();
    await app.pump(tester);
    await tester.pumpAndSettle();

    expect(find.text('كأس الشتاء'), findsOneWidget);
    expect(find.text('شغالة'), findsOneWidget);
    expect(find.text('2 مباراة • 2 لاعب'), findsOneWidget);

    await tester.ensureVisible(find.text('فتح البطولة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فتح البطولة'));
    await tester.pumpAndSettle();

    expect(find.byType(TournamentDetailsPage), findsOneWidget);
  });

  testWidgets('a paused match gets a resume shortcut that opens the game', (
    tester,
  ) async {
    await seed();
    await app.pump(tester);
    await tester.pumpAndSettle();

    expect(find.text('كمّل آخر مباراة'), findsOneWidget);
    expect(find.text('مباراة رقم 2 • كأس الشتاء'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'كمّل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final game = tester.widget<MatchGamePage>(find.byType(MatchGamePage));
    expect(game.resumeExisting, isTrue);
    expect(game.playerNames, {mona: 'منى', ali: 'علي'});
  });

  testWidgets('two resumes before the first has loaded open the match once', (
    tester,
  ) async {
    await seed();
    await app.pump(tester);
    await tester.pumpAndSettle();
    final resume = find.widgetWithText(FilledButton, 'كمّل');
    final onPressed = tester.widget<FilledButton>(resume).onPressed!;
    onPressed();
    onPressed();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(MatchGamePage, skipOffstage: false), findsOneWidget);
  });

  testWidgets('no shortcut when no match is paused', (tester) async {
    await seed(withPausedMatch: false);
    await app.pump(tester);
    await tester.pumpAndSettle();

    expect(find.text('كمّل آخر مباراة'), findsNothing);
  });

  testWidgets('the matches card lists every match, open ones first', (
    tester,
  ) async {
    await seed();
    await app.pump(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('المباريات'));
    await tester.pumpAndSettle();

    expect(find.byType(AllMatchesPage), findsOneWidget);
    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(titles, ['مباراة رقم 2', 'مباراة رقم 1']);
    expect(find.text('متوقفة'), findsOneWidget);
    expect(find.text('منتهية'), findsOneWidget);

    await tester.tap(find.text('مباراة رقم 1'));
    await tester.pumpAndSettle();
    expect(find.byType(TournamentMatchesPage), findsOneWidget);
  });

  testWidgets('a paused match in the matches list opens the game', (
    tester,
  ) async {
    await seed();
    await app.pump(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('المباريات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مباراة رقم 2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final game = tester.widget<MatchGamePage>(find.byType(MatchGamePage));
    expect(game.resumeExisting, isTrue);
  });

  testWidgets('home shows the running tournament, not a newer draft', (
    tester,
  ) async {
    await seed();
    await app.addTournament('مسودة جديدة', createdAt: DateTime(2030, 1, 1));
    await app.pump(tester);
    await tester.pumpAndSettle();

    expect(find.text('مسودة جديدة'), findsNothing);
  });

  testWidgets('reminds to back up once there are matches, until later', (
    tester,
  ) async {
    await app.pump(tester);
    await tester.pumpAndSettle();
    // Nothing to lose yet.
    expect(find.text('لسه ما عملتش نسخة احتياطية'), findsNothing);

    await seed();
    await tester.drag(find.byType(ListView).first, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('لسه ما عملتش نسخة احتياطية'), findsOneWidget);

    await tester.tap(find.text('بعدين'));
    await tester.pumpAndSettle();
    expect(find.text('لسه ما عملتش نسخة احتياطية'), findsNothing);
  });

  testWidgets('no reminder when the last backup is recent', (tester) async {
    await seed();
    await sl<AppSettings>().setLastBackupAt(
      DateTime.now().subtract(const Duration(days: 2)),
    );
    await app.pump(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('آخر نسخة احتياطية'), findsNothing);

    await tester.tap(find.byTooltip('النسخ الاحتياطي'));
    await tester.pumpAndSettle();
    expect(find.text('آخر نسخة احتياطية: من يومين'), findsOneWidget);
  });
}
