import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/errors/user_facing_error.dart';
import 'package:ludo_rank/features/tournaments/data/models/tournament_model.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_management_service.dart';
import 'package:ludo_rank/features/tournaments/presentation/pages/tournament_details_page.dart';

import '../../helpers/test_app.dart';

void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  TournamentManagementService service() => sl<TournamentManagementService>();

  Future<Tournament> load(String id) async =>
      (await sl<TournamentRepository>().getTournamentById(id))!;

  Future<String?> storedNotes(String id) async {
    final row = await (app.database.select(
      app.database.tournaments,
    )..where((t) => t.id.equals(id))).getSingle();
    return row.notes;
  }

  group('notes', () {
    test('are trimmed, and blank notes are stored as null', () async {
      final id = await app.addTournament('كأس', createdAt: DateTime(2026));
      expect((await load(id)).notes, isNull);

      final saved = await service().updateNotes(id, '  الملعب عند علي \n');
      expect(saved.notes, 'الملعب عند علي');
      expect((await load(id)).notes, 'الملعب عند علي');
      expect(await storedNotes(id), 'الملعب عند علي');

      await service().updateNotes(id, '   ');
      expect((await load(id)).notes, isNull);
      expect(await storedNotes(id), isNull);
    });

    test('can be edited in a finished or cancelled tournament', () async {
      for (final status in [
        TournamentStatus.finished,
        TournamentStatus.cancelled,
      ]) {
        final id = await app.addTournament(
          'كأس ${status.name}',
          status: status,
          createdAt: DateTime(2026),
        );
        await service().updateNotes(id, 'اتلعبت في العيد');
        final tournament = await load(id);
        expect(tournament.notes, 'اتلعبت في العيد');
        expect(tournament.status, status);
      }
    });

    test('longer than the limit are refused', () async {
      final id = await app.addTournament('كأس', createdAt: DateTime(2026));
      expect(
        () => service().updateNotes(id, 'x' * (Tournament.maxNotesLength + 1)),
        throwsA(isA<UserFacingError>()),
      );
      await service().updateNotes(id, 'x' * Tournament.maxNotesLength);
      expect((await load(id)).notes, hasLength(Tournament.maxNotesLength));
      // Counted like the text field: an emoji is one character.
      await service().updateNotes(
        id,
        '${'ع' * (Tournament.maxNotesLength - 20)}${'🎲' * 20}',
      );
    });

    test('stay when the tournament is renamed or changes status', () async {
      final id = await app.addTournament('كأس', createdAt: DateTime(2026));
      await service().updateNotes(id, 'ملاحظة');
      await service().rename(id, 'كأس الشتاء');
      await service().cancel(id);
      final tournament = await load(id);
      expect(tournament.name, 'كأس الشتاء');
      expect(tournament.notes, 'ملاحظة');
    });

    test('the model maps empty stored notes to null', () {
      final model = TournamentModel.fromEntity(
        Tournament(
          id: 't',
          name: 'كأس',
          status: TournamentStatus.draft,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
          notes: '  ',
        ),
      );
      expect(model.toCompanion().notes.value, isNull);
      expect(Tournament.cleanNotes(' a '), 'a');
      expect(Tournament.cleanNotes(null), isNull);
    });
  });

  group('screen', () {
    testWidgets('notes are added from the menu and shown on the page', (
      tester,
    ) async {
      final id = await app.addTournament('كأس', createdAt: DateTime(2026));

      await app.pumpPage(tester, TournamentDetailsPage(tournamentId: id));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tournament-notes')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('tournament-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إضافة ملاحظات'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('tournament-notes-field')),
        'كل ماتش 4 لاعيبة\nوالنهائي يوم الجمعة',
      );
      await tester.tap(find.byKey(const ValueKey('save-notes')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('tournament-notes')), findsOneWidget);
      expect(
        find.text('كل ماتش 4 لاعيبة\nوالنهائي يوم الجمعة'),
        findsOneWidget,
      );
      expect((await load(id)).notes, 'كل ماتش 4 لاعيبة\nوالنهائي يوم الجمعة');

      // The menu now offers to edit them.
      await tester.tap(find.byKey(const ValueKey('tournament-menu')));
      await tester.pumpAndSettle();
      expect(find.text('تعديل الملاحظات'), findsOneWidget);
    });

    testWidgets('a finished tournament\'s notes can be edited and cleared', (
      tester,
    ) async {
      final id = await app.addTournament(
        'كأس',
        status: TournamentStatus.finished,
        createdAt: DateTime(2026),
      );
      await service().updateNotes(id, 'ملاحظة قديمة');

      await app.pumpPage(tester, TournamentDetailsPage(tournamentId: id));
      await tester.pumpAndSettle();
      expect(find.text('ملاحظة قديمة'), findsOneWidget);

      // Tapping the notes opens the editor too.
      await tester.tap(find.byKey(const ValueKey('tournament-notes')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('tournament-notes-field')),
        '  ',
      );
      await tester.tap(find.byKey(const ValueKey('save-notes')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('tournament-notes')), findsNothing);
      expect((await load(id)).notes, isNull);
    });
  });
}
