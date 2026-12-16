import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/theme/app_theme.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/tournaments/domain/default_tournament_name.dart';
import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';

import 'package:ludo_rank/features/tournaments/data/data_sources/local/tournament_dao.dart';
import 'package:ludo_rank/features/tournaments/data/repositories/tournament_repository_impl.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';

import '../../../helpers/test_app.dart';

void main() {
  group('DefaultTournamentName', () {
    test('weekday, day, month and year: "We 9-Dec-2026"', () {
      expect(
        DefaultTournamentName.forDate(DateTime(2026, 12, 9)),
        'We 9-Dec-2026',
      );
      expect(
        [
          for (var day = 7; day <= 13; day++)
            DefaultTournamentName.forDate(DateTime(2026, 12, day)),
        ],
        [
          'Mo 7-Dec-2026',
          'Tu 8-Dec-2026',
          'We 9-Dec-2026',
          'Th 10-Dec-2026',
          'Fr 11-Dec-2026',
          'Sa 12-Dec-2026',
          'Su 13-Dec-2026',
        ],
      );
      expect(
        [
          for (var month = 1; month <= 12; month++)
            DefaultTournamentName.forDate(
              DateTime(2027, month, 1),
            ).split('-')[1],
        ],
        [
          'Jan',
          'Feb',
          'Mar',
          'Apr',
          'May',
          'Jun',
          'Jul',
          'Aug',
          'Sep',
          'Oct',
          'Nov',
          'Dec',
        ],
      );
    });

    test('a name already taken gets (2), (3)…', () {
      const base = 'We 9-Dec-2026';
      expect(DefaultTournamentName.unique(base, ['كأس']), base);
      expect(DefaultTournamentName.unique(base, [base]), '$base (2)');
      expect(
        DefaultTournamentName.unique(base, [' $base ', '$base (2)']),
        '$base (3)',
      );
    });
  });

  group('the create-tournament dialog', () {
    final app = TestApp();
    setUp(app.setUp);
    tearDown(app.tearDown);

    TextFormField field(WidgetTester tester) =>
        tester.widget<TextFormField>(find.byType(TextFormField));

    Future<void> openDialog(WidgetTester tester) async {
      await tester.tap(find.text('إنشاء بطولة جديدة'));
      await tester.pumpAndSettle();
    }

    testWidgets('starts with today\'s name selected, and a second one on the '
        'same day gets (2)', (tester) async {
      final today = DefaultTournamentName.forDate(DateTime.now());
      await app.pump(tester);
      await tester.pumpAndSettle();
      await openDialog(tester);

      final controller = field(tester).controller!;
      expect(controller.text, today);
      expect(controller.selection.start, 0);
      expect(controller.selection.end, today.length);

      await tester.tap(find.text('إنشاء'));
      await tester.pumpAndSettle();
      final saved = await sl<TournamentRepository>().getAllTournaments();
      expect(saved.single.name, today);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('إنشاء بطولة جديدة'));
      await tester.pumpAndSettle();
      await openDialog(tester);
      expect(field(tester).controller!.text, '$today (2)');
    });

    testWidgets('a quick "إنشاء" still gets the numbered name', (tester) async {
      final today = DefaultTournamentName.forDate(DateTime.now());
      await app.addTournament(today, createdAt: DateTime(2026));
      await app.pump(tester);
      await tester.pumpAndSettle();

      // Tap "إنشاء" as soon as the dialog shows, without waiting.
      await tester.tap(find.text('إنشاء بطولة جديدة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('إنشاء'));
      await tester.pumpAndSettle();

      final names = [
        for (final t in await sl<TournamentRepository>().getAllTournaments())
          t.name,
      ];
      expect(names, unorderedEquals([today, '$today (2)']));
    });

    testWidgets('two quick taps on "إنشاء" make one tournament', (
      tester,
    ) async {
      await app.pump(tester);
      await tester.pumpAndSettle();
      await openDialog(tester);

      await tester.tap(find.text('إنشاء'));
      await tester.tap(find.text('إنشاء'), warnIfMissed: false);
      await tester.pumpAndSettle();

      final saved = await sl<TournamentRepository>().getAllTournaments();
      expect(saved, hasLength(1));
    });

    testWidgets('"إلغاء" is locked while "إنشاء" is saving', (tester) async {
      // The save is held open, so the dialog is checked mid-save, however
      // the router closes it afterwards.
      final held = _HeldTournamentRepository(sl<TournamentDao>());
      sl
        ..unregister<TournamentRepository>()
        ..registerLazySingleton<TournamentRepository>(() => held);
      await app.pump(tester);
      await tester.pumpAndSettle();
      await openDialog(tester);

      await tester.tap(find.text('إنشاء'));
      await tester.pump();

      final cancel = tester.widget<TextButton>(
        find.ancestor(
          of: find.text('إلغاء'),
          matching: find.byType(TextButton),
        ),
      );
      expect(cancel.onPressed, isNull);
      held.release.complete();
      await tester.pumpAndSettle();
      expect(find.text('إلغاء'), findsNothing);
    });

    testWidgets('a tap in the field before the check still gets (2)', (
      tester,
    ) async {
      final today = DefaultTournamentName.forDate(DateTime.now());
      await app.addTournament(today, createdAt: DateTime(2026));
      await app.pump(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.text('إنشاء بطولة جديدة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byType(TextFormField));
      await tester.pumpAndSettle();

      final controller = field(tester).controller!;
      expect(controller.text, '$today (2)');
      // The tap placed the cursor, so the name is not selected again.
      expect(controller.selection.isCollapsed, isTrue);
    });

    testWidgets('typing replaces the default name', (tester) async {
      await app.pump(tester);
      await tester.pumpAndSettle();
      await openDialog(tester);

      await tester.enterText(find.byType(TextFormField), 'دوري الجمعة');
      await tester.tap(find.text('إنشاء'));
      await tester.pumpAndSettle();

      final saved = await sl<TournamentRepository>().getAllTournaments();
      expect(saved.single.name, 'دوري الجمعة');
    });

    for (final (width, expected) in [
      (360.0, 328.0),
      (412.0, 380.0),
      (800.0, 520.0),
    ]) {
      testWidgets('is $expected wide on a ${width.toInt()}dp screen', (
        tester,
      ) async {
        await app.pump(tester, theme: AppTheme.light);
        tester.view.physicalSize = Size(width * 2.75, 2340);
        await tester.pumpAndSettle();
        await openDialog(tester);

        final dialog = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Material),
        );
        expect(tester.getSize(dialog.first).width, expected);
      });
    }
  });
}

class _HeldTournamentRepository extends TournamentRepositoryImpl {
  _HeldTournamentRepository(super.dao);

  final release = Completer<void>();

  @override
  Future<void> addTournament(Tournament tournament) async {
    await release.future;
    return super.addTournament(tournament);
  }
}
