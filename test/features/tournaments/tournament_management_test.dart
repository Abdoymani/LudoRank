import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/database/database.dart'
    show MatchPlayerStatsCompanion;
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/players/presentation/pages/players_page.dart';
import 'package:ludo_rank/features/players/domain/repositories/player_repository.dart';
import 'package:ludo_rank/features/tournament_players/domain/repositories/tournament_player_repository.dart';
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

  Matcher refused(String containing) => throwsA(
    isA<UserFacingError>().having(
      (e) => e.message,
      'message',
      contains(containing),
    ),
  );

  group('service', () {
    test('permissions follow the status and the match count', () {
      final draft = TournamentPermissions.of(TournamentStatus.draft, 0);
      expect(
        [draft.canRename, draft.canEditModes, draft.canCancel, draft.canDelete],
        [true, true, true, true],
      );
      final running = TournamentPermissions.of(TournamentStatus.running, 2);
      expect(
        [
          running.canRename,
          running.canEditModes,
          running.canCancel,
          running.canDelete,
        ],
        [true, false, true, false],
      );
      final finished = TournamentPermissions.of(TournamentStatus.finished, 2);
      expect([finished.canCancel, finished.canEditModes], [false, false]);
      final unknown = TournamentPermissions.of(TournamentStatus.unknown, 0);
      expect(unknown.canRename, isFalse);
    });

    test('rename trims and checks the name', () async {
      final id = await app.addTournament('قديم', createdAt: DateTime(2026));
      await service().rename(id, '  دوري الجمعة  ');
      expect((await load(id)).name, 'دوري الجمعة');

      await expectLater(service().rename(id, '   '), refused('اسم'));
      await expectLater(service().rename(id, 'x' * 31), refused('طويل'));
    });

    test('modes can be edited only before the first match', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final id = await app.addTournament(
        'كأس',
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );

      await service().updateGameModes(id, {GameMode.hunter, GameMode.fast});
      expect((await load(id)).gameModes, {GameMode.fast, GameMode.hunter});

      await app.addMatch(id, playerIds: [ali, mona]);
      await expectLater(
        service().updateGameModes(id, {GameMode.classic}),
        refused('قبل أول مباراة'),
      );
      expect((await load(id)).gameModes, {GameMode.fast, GameMode.hunter});
    });

    test(
      'cancel closes the tournament and its unfinished matches only',
      () async {
        final ali = await app.addPlayer('علي');
        final mona = await app.addPlayer('منى');
        final id = await app.addTournament(
          'كأس',
          status: TournamentStatus.running,
          createdAt: DateTime(2026),
          playerIds: [ali, mona],
        );
        final finished = await app.addMatch(
          id,
          playerIds: [ali, mona],
          status: MatchStatus.finished,
        );
        final playing = await app.addMatch(
          id,
          playerIds: [mona, ali],
          status: MatchStatus.playing,
        );
        await app.database.customStatement(
          "UPDATE matches SET game_state_json = '{}' WHERE id = ?",
          [playing],
        );

        await service().cancel(id);

        expect((await load(id)).status, TournamentStatus.cancelled);
        final matches = sl<MatchRepository>();
        expect((await matches.getById(finished))!.status, MatchStatus.finished);
        expect((await matches.getById(playing))!.status, MatchStatus.cancelled);
        final row = await app.database
            .customSelect(
              "SELECT game_state_json AS j FROM matches WHERE id = '$playing'",
            )
            .getSingle();
        expect(row.data['j'], isNull);

        await expectLater(service().cancel(id), refused('اتلغت'));
      },
    );

    test('only a tournament without matches can be deleted', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final empty = await app.addTournament(
        'فاضية',
        createdAt: DateTime(2026),
        playerIds: [ali],
      );
      await service().delete(empty);
      expect(await sl<TournamentRepository>().getTournamentById(empty), isNull);
      expect(
        await sl<TournamentPlayerRepository>().getTournamentPlayers(empty),
        isEmpty,
      );

      final played = await app.addTournament(
        'فيها ماتش',
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );
      await app.addMatch(played, playerIds: [ali, mona]);
      await expectLater(service().delete(played), refused('تلغيها'));
    });

    test(
      'a participant leaves only if they have no match that counts',
      () async {
        final ali = await app.addPlayer('علي');
        final mona = await app.addPlayer('منى');
        final sara = await app.addPlayer('سارة');
        final id = await app.addTournament(
          'كأس',
          status: TournamentStatus.running,
          createdAt: DateTime(2026),
          playerIds: [ali, mona, sara],
        );
        await app.addMatch(
          id,
          playerIds: [ali, mona],
          status: MatchStatus.cancelled,
        );
        await app.addMatch(id, playerIds: [mona, sara]);

        expect(await service().playersWithMatches(id), {mona, sara});

        // Ali only played a cancelled match.
        await service().removePlayer(id, ali);
        await expectLater(service().removePlayer(id, sara), refused('مينفعش'));

        final left = await sl<TournamentPlayerRepository>()
            .getTournamentPlayers(id);
        expect(left.map((p) => p.playerId).toSet(), {mona, sara});
      },
    );

    test('a player is deleted only when they never played', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final sara = await app.addPlayer('سارة');
      final hadi = await app.addPlayer('هادي');
      final id = await app.addTournament(
        'كأس',
        createdAt: DateTime(2026),
        playerIds: [ali, mona, sara, hadi],
      );
      await app.addMatch(
        id,
        playerIds: [ali, mona],
        status: MatchStatus.cancelled,
      );

      // A cancelled match does not count.
      for (final id in [ali, mona, sara, hadi]) {
        expect(await service().canDeletePlayer(id), isTrue);
      }
      await service().deletePlayer(sara);
      expect(await sl<PlayerRepository>().getPlayerById(sara), isNull);
      final left = await sl<TournamentPlayerRepository>().getTournamentPlayers(
        id,
      );
      expect(left.map((p) => p.playerId).toSet(), {ali, mona, hadi});

      // Ali only has a cancelled match: only his own row goes. The match
      // stays in the history with Mona's row.
      await service().deletePlayer(ali);
      expect(await sl<PlayerRepository>().getPlayerById(ali), isNull);
      final matches = await sl<MatchRepository>().getTournamentMatches(id);
      expect(matches, hasLength(1));
      expect(matches.single.status, MatchStatus.cancelled);
      final rows = await app.database
          .customSelect('SELECT player_id FROM match_players')
          .get();
      expect(rows.map((r) => r.read<String>('player_id')), [mona]);
      final broken = await app.database
          .customSelect('PRAGMA foreign_key_check')
          .get();
      expect(broken, isEmpty);

      // A match that was not cancelled still protects the player.
      await app.addMatch(id, playerIds: [mona, hadi]);
      expect(await service().canDeletePlayer(hadi), isFalse);
      await expectLater(service().deletePlayer(hadi), refused('مباريات'));
    });

    test('a player in a finished tournament cannot be deleted', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final sara = await app.addPlayer('سارة');
      final id = await app.addTournament(
        'كأس قديم',
        status: TournamentStatus.finished,
        createdAt: DateTime(2026),
        playerIds: [ali, mona, sara],
      );
      // Sara is in the finished tournament but only in a cancelled match.
      await app.addMatch(
        id,
        playerIds: [mona, sara],
        status: MatchStatus.cancelled,
      );

      for (final id in [ali, mona, sara]) {
        expect(await service().canDeletePlayer(id), isFalse);
      }
      await expectLater(service().deletePlayer(sara), refused('أرشفه'));
      await expectLater(service().deletePlayer(ali), refused('أرشفه'));
      final left = await sl<TournamentPlayerRepository>().getTournamentPlayers(
        id,
      );
      expect(left.map((p) => p.playerId).toSet(), {ali, mona, sara});
      expect(await sl<PlayerRepository>().getPlayerById(sara), isNotNull);
    });

    test('a deleted player leaves their cancelled match with its original '
        'count and a "deleted" mark (decision 2026-12-06)', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final sara = await app.addPlayer('سارة');
      final id = await app.addTournament(
        'كأس',
        status: TournamentStatus.running,
        createdAt: DateTime(2026),
        playerIds: [ali, mona, sara],
      );
      final matchId = await app.addMatch(
        id,
        playerIds: [ali, mona, sara],
        status: MatchStatus.cancelled,
      );
      await app.database.customStatement(
        "UPDATE matches SET game_state_json = '{}' WHERE id = '$matchId'",
      );

      await service().deletePlayer(mona);
      final match = await app.database
          .customSelect(
            'SELECT players_count AS n, game_state_json AS s FROM matches',
          )
          .getSingle();
      // The count stays 3: seats (and their colours) keep their meaning.
      expect(match.read<int>('n'), 3);
      expect(match.read<String?>('s'), isNull);
      expect(await sl<MatchRepository>().deletedPlayers(id), {
        matchId: const CancelledMatchRoster(original: 3, present: 2),
      });
    });

    test('a cancelled match goes with its last player', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final id = await app.addTournament(
        'كأس',
        status: TournamentStatus.running,
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );
      await app.addMatch(
        id,
        playerIds: [ali, mona],
        status: MatchStatus.cancelled,
      );

      await service().deletePlayer(ali);
      expect(
        await sl<MatchRepository>().getTournamentMatches(id),
        hasLength(1),
      );
      await service().deletePlayer(mona);
      expect(await sl<MatchRepository>().getTournamentMatches(id), isEmpty);
      expect(await sl<MatchRepository>().deletedPlayers(id), isEmpty);
    });

    test('a match recounted by an older version still shows its deleted '
        'player from the highest seat', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final sara = await app.addPlayer('سارة');
      final id = await app.addTournament(
        'كأس',
        status: TournamentStatus.running,
        createdAt: DateTime(2026),
        playerIds: [ali, mona, sara],
      );
      final matchId = await app.addMatch(
        id,
        playerIds: [ali, mona, sara],
        status: MatchStatus.cancelled,
      );
      // What 2026-12-05 left behind: mona (seat 2) gone, count lowered.
      await app.database.customStatement(
        "DELETE FROM match_players WHERE player_id = '$mona'",
      );
      await app.database.customStatement(
        "UPDATE matches SET players_count = 2 WHERE id = '$matchId'",
      );

      expect(await sl<MatchRepository>().deletedPlayers(id), {
        matchId: const CancelledMatchRoster(original: 3, present: 2),
      });
    });

    test('an empty cancelled match left by an older version is swept on the '
        'next delete', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final id = await app.addTournament(
        'كأس',
        status: TournamentStatus.running,
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );
      final matchId = await app.addMatch(
        id,
        playerIds: [ali],
        status: MatchStatus.cancelled,
      );
      await app.database.customStatement(
        "DELETE FROM match_players WHERE match_id = '$matchId'",
      );

      await service().deletePlayer(mona);
      expect(await sl<MatchRepository>().getTournamentMatches(id), isEmpty);
    });

    test('the sweep leaves finished tournaments alone', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final id = await app.addTournament(
        'خلصت',
        status: TournamentStatus.running,
        createdAt: DateTime(2026),
        playerIds: [ali],
      );
      final matchId = await app.addMatch(
        id,
        playerIds: [ali],
        status: MatchStatus.cancelled,
      );
      await app.database.customStatement(
        "DELETE FROM match_players WHERE match_id = '$matchId'",
      );
      await app.database.customStatement(
        "UPDATE tournaments SET status = 'finished' WHERE id = '$id'",
      );

      await service().deletePlayer(mona);
      expect(
        await sl<MatchRepository>().getTournamentMatches(id),
        hasLength(1),
      );
    });

    test(
      'deleting players keeps the others in their seats (and colours)',
      () async {
        final ids = [
          for (final n in ['علي', 'منى', 'سارة', 'هادي'])
            await app.addPlayer(n),
        ];
        final id = await app.addTournament(
          'كأس',
          status: TournamentStatus.running,
          createdAt: DateTime(2026),
          playerIds: ids,
        );
        final match = await app.addMatch(
          id,
          playerIds: ids,
          status: MatchStatus.cancelled,
        );

        // The last seat and a middle one.
        await service().deletePlayer(ids[3]);
        await service().deletePlayer(ids[1]);

        final rows = await (app.database.select(
          app.database.matchPlayers,
        )..where((t) => t.matchId.equals(match))).get();
        expect(
          {for (final r in rows) r.playerId: r.seat},
          {ids[0]: 1, ids[2]: 3},
        );
        final roster = (await sl<MatchRepository>().deletedPlayers(id))[match]!;
        expect([roster.original, roster.present], [4, 2]);
      },
    );

    test('deleting a tournament takes its cancelled matches with their '
        'players and stats', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final id = await app.addTournament(
        'غلطة',
        status: TournamentStatus.running,
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );
      final match = await app.addMatch(
        id,
        playerIds: [ali, mona],
        status: MatchStatus.cancelled,
      );
      await app.database
          .into(app.database.matchPlayerStats)
          .insert(
            MatchPlayerStatsCompanion.insert(matchId: match, playerId: ali),
          );

      await service().delete(id);
      expect(await app.database.select(app.database.matches).get(), isEmpty);
      expect(
        await app.database.select(app.database.matchPlayers).get(),
        isEmpty,
      );
      expect(
        await app.database.select(app.database.matchPlayerStats).get(),
        isEmpty,
      );
    });

    test('cancelled matches never lock a tournament', () async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final id = await app.addTournament(
        'غلطة',
        status: TournamentStatus.running,
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );
      await app.addMatch(
        id,
        playerIds: [ali, mona],
        status: MatchStatus.cancelled,
      );

      final allowed = await service().permissions(id);
      expect([allowed.canEditModes, allowed.canDelete], [true, true]);
      await service().updateGameModes(id, {GameMode.classic});
      expect((await load(id)).gameModes, {GameMode.classic});

      final counts = await sl<TournamentRepository>().getTournamentCounts();
      expect(counts[id]!.matches, 0);

      await service().delete(id);
      expect(await sl<TournamentRepository>().getTournamentById(id), isNull);
      final left = await app.database
          .customSelect('SELECT COUNT(*) AS n FROM matches')
          .getSingle();
      expect(left.data['n'], 0);
    });
  });

  group('screens', () {
    testWidgets('rename and cancel from the tournament menu', (tester) async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final id = await app.addTournament(
        'كأس قديم',
        status: TournamentStatus.running,
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );
      await app.addMatch(id, playerIds: [ali, mona]);

      await app.pumpPage(tester, TournamentDetailsPage(tournamentId: id));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tournament-menu')));
      await tester.pumpAndSettle();
      // Running with a match: modes are locked, no delete.
      expect(find.text('تعديل الأنماط (قبل أول مباراة)'), findsOneWidget);
      expect(find.text('مسح البطولة'), findsNothing);

      await tester.tap(find.text('تغيير الاسم'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'كأس الشتاء');
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('كأس الشتاء'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('tournament-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء البطولة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-cancel-tournament')));
      await tester.pumpAndSettle();

      expect((await load(id)).status, TournamentStatus.cancelled);
      expect(find.text('ملغاة'), findsWidgets);
    });

    testWidgets('an empty draft can be deleted, and players removed', (
      tester,
    ) async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      final id = await app.addTournament(
        'مسودة',
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );

      await app.pumpPage(tester, TournamentDetailsPage(tournamentId: id));
      await tester.pumpAndSettle();

      await tester.tap(find.text('اللاعبين (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('remove-$ali')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('confirm-remove-participant')),
      );
      await tester.pumpAndSettle();
      expect(find.text('اللاعبين (1)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('tournament-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('مسح البطولة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-delete-tournament')));
      await tester.pumpAndSettle();

      expect(await sl<TournamentRepository>().getTournamentById(id), isNull);
    });

    testWidgets('a player without matches can be deleted from the list', (
      tester,
    ) async {
      final ali = await app.addPlayer('علي');
      final mona = await app.addPlayer('منى');
      await app.addPlayer('سارة');
      final id = await app.addTournament(
        'كأس',
        createdAt: DateTime(2026),
        playerIds: [ali, mona],
      );
      await app.addMatch(id, playerIds: [ali, mona]);

      await app.pumpPage(tester, const PlayersPage());
      await tester.pumpAndSettle();

      // Ali played: no delete button.
      await tester.tap(find.text('علي'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('delete-player')), findsNothing);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('سارة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('delete-player')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-delete-player')));
      await tester.pumpAndSettle();

      expect(find.text('سارة'), findsNothing);
      expect(await sl<PlayerRepository>().getAllPlayers(), hasLength(2));
    });
  });
}
