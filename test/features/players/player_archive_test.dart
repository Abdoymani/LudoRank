import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/app/app_routes.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/players/domain/repositories/player_repository.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'package:ludo_rank/features/players/presentation/providers/player_provider.dart';
import 'package:ludo_rank/features/players/presentation/widgets/archived_label.dart';
import 'package:ludo_rank/features/tournament_players/presentation/pages/select_players_page.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/presentation/pages/tournament_details_page.dart';

import '../../helpers/test_app.dart';

void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  Future<void> archive(String id) async {
    final player = (await sl<PlayerRepository>().getPlayerById(id))!;
    await sl<PlayerProvider>().setArchived(player, archived: true);
  }

  Future<bool> isActive(String id) async =>
      (await sl<PlayerRepository>().getPlayerById(id))!.isActive;

  test('archiving keeps the player, their name and their record', () async {
    final ali = await app.addPlayer('علي');
    final mona = await app.addPlayer('منى');
    final cup = await app.addTournament(
      'كأس',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali, mona],
    );
    await app.addMatch(
      cup,
      playerIds: [ali, mona],
      status: MatchStatus.finished,
    );

    // The provider is a factory: keep one instance.
    final provider = sl<PlayerProvider>();
    await provider.setArchived(
      (await sl<PlayerRepository>().getPlayerById(ali))!,
      archived: true,
    );

    expect(await isActive(ali), isFalse);
    expect(provider.players.map((p) => p.id), containsAll([ali, mona]));
    expect(provider.activePlayers.map((p) => p.id), [mona]);
    expect(provider.archivedCount, 1);
    expect(provider.getPlayerName(ali), 'علي');
    expect(provider.statsFor(ali).wins, 1);
    expect((await sl<PlayerInsightsService>().load(ali)).matches, 1);

    await provider.setArchived(provider.getPlayerById(ali)!, archived: false);
    expect(await isActive(ali), isTrue);
    expect(provider.archivedCount, 0);
  });

  testWidgets('the players page archives a player and can show them again', (
    tester,
  ) async {
    late String ali;
    await tester.runAsync(() async {
      ali = await app.addPlayer('علي');
      await app.addPlayer('منى');
    });

    await app.pump(tester, location: AppRoutes.players);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('show-archived')), findsNothing);

    await tester.tap(find.byKey(ValueKey('archive-player-$ali')));
    await tester.pumpAndSettle();

    // Hidden from the list by default.
    expect(find.text('علي'), findsNothing);
    expect(find.text('منى'), findsOneWidget);
    expect(find.text('إظهار المؤرشفين (1)'), findsOneWidget);
    expect(await tester.runAsync(() => isActive(ali)), isFalse);

    await tester.tap(find.byKey(const ValueKey('show-archived')));
    await tester.pumpAndSettle();
    expect(find.text('علي'), findsOneWidget);
    expect(find.byType(ArchivedLabel), findsOneWidget);
    expect(find.byTooltip('رجّعه من الأرشيف'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('archive-player-$ali')));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(() => isActive(ali)), isTrue);
    expect(find.byType(ArchivedLabel), findsNothing);
    expect(find.byKey(const ValueKey('show-archived')), findsNothing);
    expect(find.text('علي'), findsOneWidget);
  });

  testWidgets(
    'a player in a finished tournament has no delete, only the archive hint',
    (tester) async {
      await tester.runAsync(() async {
        final ali = await app.addPlayer('علي');
        await app.addPlayer('منى');
        await app.addTournament(
          'كأس قديم',
          status: TournamentStatus.finished,
          createdAt: DateTime(2026),
          playerIds: [ali],
        );
      });

      await app.pump(tester, location: AppRoutes.players);
      await tester.pumpAndSettle();

      await tester.tap(find.text('علي'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('delete-player')), findsNothing);
      expect(find.byKey(const ValueKey('delete-blocked-hint')), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      // Mona is in no tournament: she can be deleted, no hint.
      await tester.tap(find.text('منى'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('delete-player')), findsOneWidget);
      expect(find.byKey(const ValueKey('delete-blocked-hint')), findsNothing);
    },
  );

  testWidgets('the undo in the message brings the player back', (tester) async {
    late String ali;
    await tester.runAsync(() async {
      ali = await app.addPlayer('علي');
    });

    await app.pump(tester, location: AppRoutes.players);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('archive-player-$ali')));
    await tester.pumpAndSettle();
    expect(find.text('كل اللاعبين في الأرشيف'), findsOneWidget);

    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(() => isActive(ali)), isTrue);
    expect(find.text('علي'), findsOneWidget);
  });

  testWidgets('archived players are not offered when adding players', (
    tester,
  ) async {
    final ali = await app.addPlayer('علي');
    await app.addPlayer('منى');
    await archive(ali);

    await app.pumpPage(tester, const SelectPlayersPage(tournamentId: 't'));
    await tester.pumpAndSettle();

    expect(find.text('منى'), findsOneWidget);
    expect(find.text('علي'), findsNothing);
  });

  testWidgets('when every player is archived the picker says so', (
    tester,
  ) async {
    final ali = await app.addPlayer('علي');
    await archive(ali);

    await app.pumpPage(tester, const SelectPlayersPage(tournamentId: 't'));
    await tester.pumpAndSettle();

    expect(find.text('كل اللاعبين في الأرشيف'), findsOneWidget);
  });

  testWidgets('an archived player stays in the tournament and its standings', (
    tester,
  ) async {
    final ali = await app.addPlayer('علي');
    final mona = await app.addPlayer('منى');
    final cup = await app.addTournament(
      'كأس',
      status: TournamentStatus.running,
      createdAt: DateTime(2026),
      playerIds: [ali, mona],
    );
    await app.addMatch(
      cup,
      playerIds: [ali, mona],
      status: MatchStatus.finished,
    );
    await archive(ali);

    await app.pumpPage(tester, TournamentDetailsPage(tournamentId: cup));
    await tester.pumpAndSettle();

    // In the standings, by name.
    expect(find.text('علي'), findsWidgets);
    await tester.ensureVisible(find.text('اللاعبين (2)'));
    await tester.tap(find.text('اللاعبين (2)'));
    await tester.pumpAndSettle();
    expect(find.byType(ArchivedLabel), findsOneWidget);
  });
}
