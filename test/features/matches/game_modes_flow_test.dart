import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:ludo_rank/core/database/database.dart' show AppDatabase;
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/Use-cases/create_match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_service.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';

import '../../helpers/test_app.dart';

/// Game modes from the tournament to the board: stored, enforced when a
/// match is created, and used when it starts.
void main() {
  final app = TestApp();

  setUp(app.setUp);
  tearDown(app.tearDown);

  late List<String> playerIds;

  Future<String> seed(Set<GameMode> modes) async {
    playerIds = [
      for (final name in ['علي', 'منى', 'سارة']) await app.addPlayer(name),
    ];
    return app.addTournament(
      'كأس الأنماط',
      status: TournamentStatus.running,
      createdAt: DateTime(2026, 5, 1),
      playerIds: playerIds,
      gameModes: modes,
    );
  }

  Future<void> create(String tournamentId, GameMode mode, String id) {
    final now = DateTime(2026, 5, 2);
    return sl<CreateMatch>()(
      match: Match(
        id: id,
        tournamentId: tournamentId,
        playersCount: 2,
        status: MatchStatus.pending,
        createdAt: now,
        updatedAt: now,
        gameModeId: mode.id,
      ),
      players: [
        for (var i = 0; i < 2; i++)
          MatchPlayer(
            id: '$id-mp$i',
            matchId: id,
            playerId: playerIds[i],
            seat: i + 1,
            points: 0,
            finished: false,
          ),
      ],
    );
  }

  test('a tournament keeps its modes', () async {
    final id = await seed({GameMode.hunter, GameMode.fast});
    final tournament = await sl<TournamentRepository>().getTournamentById(id);
    expect(tournament!.gameModes, {GameMode.fast, GameMode.hunter});
  });

  test('a match must use one of the tournament\'s modes', () async {
    final id = await seed({GameMode.fast, GameMode.hunter});

    await expectLater(create(id, GameMode.classic, 'm1'), throwsStateError);
    expect(await sl<MatchRepository>().getTournamentMatches(id), isEmpty);

    await create(id, GameMode.hunter, 'm2');
    final match = (await sl<MatchRepository>().getTournamentMatches(id)).single;
    expect(match.gameMode, GameMode.hunter);
  });

  test('starting a match uses its mode\'s rules', () async {
    final id = await seed({GameMode.classic});
    await create(id, GameMode.classic, 'm1');

    final session = await sl<MatchGameService>().startMatch(
      matchId: 'm1',
      playerNames: {playerIds[0]: 'علي', playerIds[1]: 'منى'},
      random: Random(1),
    );

    expect(session.state.rules, GameMode.classic.rules);
    // Classic: nobody starts on the board.
    for (final player in session.state.players) {
      expect(player.tokens.every((t) => t.isInitial), isTrue);
    }
  });

  testWidgets('one mode: the match uses it with no choice', (tester) async {
    final id = await seed({GameMode.twoTokens});
    await app.pumpPage(tester, CreateMatchPage(tournamentId: id));
    await tester.pumpAndSettle();

    expect(find.text('نمط المباراة: سباق القطعتين'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('several modes: create waits until one is picked', (
    tester,
  ) async {
    final id = await seed({GameMode.fast, GameMode.hunter});
    await app.pumpPage(tester, CreateMatchPage(tournamentId: id));
    await tester.pumpAndSettle();

    await tester.tap(find.text('2 لاعبين'));
    await tester.pumpAndSettle();
    for (final name in ['علي', 'منى']) {
      await tester.ensureVisible(find.text(name));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
    }
    await tester.pump();

    ElevatedButton button() => tester.widget<ElevatedButton>(
      find.ancestor(
        of: find.text('إنشاء المباراة'),
        matching: find.byWidgetPredicate((w) => w is ElevatedButton),
      ),
    );

    expect(find.text('اختار نمط المباراة.'), findsOneWidget);
    expect(button().onPressed, isNull);

    await tester.ensureVisible(find.byKey(const ValueKey('match-mode-hunter')));
    await tester.tap(find.byKey(const ValueKey('match-mode-hunter')));
    await tester.pump();

    expect(button().onPressed, isNotNull);
    expect(find.text(GameMode.hunter.description), findsOneWidget);
  });

  testWidgets('the tournament picker never ends up empty', (tester) async {
    var selected = {GameMode.fast};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => GameModesPicker(
              selected: selected,
              onChanged: (modes) => setState(() => selected = modes),
            ),
          ),
        ),
      ),
    );

    // Unticking the last mode keeps it.
    await tester.tap(find.byKey(const ValueKey('game-mode-fast')));
    await tester.pump();
    expect(selected, {GameMode.fast});

    await tester.tap(find.byKey(const ValueKey('game-mode-all')));
    await tester.pump();
    expect(selected, GameMode.values.toSet());

    await tester.tap(find.byKey(const ValueKey('game-mode-classic')));
    await tester.pump();
    expect(selected, {GameMode.fast, GameMode.twoTokens, GameMode.hunter});
  });

  group('schema 6 -> 7', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ludorank_v7_');
    });
    tearDown(() => dir.delete(recursive: true));

    test('existing tournaments and matches become Fast', () async {
      final path = '${dir.path}/db.sqlite';

      // A schema-7 file turned back into schema 6.
      final fresh = AppDatabase.forTesting(NativeDatabase(File(path)));
      await fresh.customSelect('SELECT 1').get();
      await fresh.close();

      final raw = sqlite.sqlite3.open(path);
      raw.execute('ALTER TABLE tournaments DROP COLUMN game_modes');
      raw.execute('ALTER TABLE matches DROP COLUMN game_mode');
      raw.execute(
        "INSERT INTO tournaments (id, name, status, created_at, "
        "updated_at) VALUES ('t1', 'قديمة', 'running', 0, 0)",
      );
      raw.execute(
        "INSERT INTO matches (id, tournament_id, match_number, status, "
        "created_at, updated_at, players_count) "
        "VALUES ('m1', 't1', 1, 'pending', 0, 0, 2)",
      );
      raw.execute('PRAGMA user_version = 6');
      raw.close();

      final db = AppDatabase.forTesting(NativeDatabase(File(path)));
      addTearDown(db.close);

      final tournament = await db.select(db.tournaments).getSingle();
      final match = await db.select(db.matches).getSingle();
      expect(tournament.gameModes, 'fast');
      expect(match.gameMode, 'fast');

      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), fresh.schemaVersion);
    });
  });
}
