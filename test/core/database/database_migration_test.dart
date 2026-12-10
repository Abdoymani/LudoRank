import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  late Directory tempDirectory;
  late File databaseFile;
  late AppDatabase database;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'ludorank_migration_test_',
    );

    databaseFile = File('${tempDirectory.path}/ludorank_v2.db');

    _createVersion2Database(databaseFile.path);

    database = AppDatabase.forTesting(NativeDatabase(databaseFile));
  });

  tearDown(() async {
    await database.close();

    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test(
    'migrates schema 2 to the latest schema and preserves old data',
    () async {
      // Opening the database triggers Drift migration.
      final matches = await database.select(database.matches).get();
      final players = await database.select(database.players).get();
      final tournaments = await database.select(database.tournaments).get();
      final matchPlayers = await database.select(database.matchPlayers).get();

      // Verify existing records were preserved.
      expect(tournaments, hasLength(1));
      expect(tournaments.single.id, 'tournament-1');
      expect(tournaments.single.name, 'Migration Tournament');

      expect(players, hasLength(2));
      expect(players.map((player) => player.id).toSet(), {
        'player-1',
        'player-2',
      });

      expect(matches, hasLength(1));
      expect(matches.single.id, 'match-1');
      expect(matches.single.tournamentId, 'tournament-1');
      expect(matches.single.status, 'playing');

      expect(matchPlayers, hasLength(2));

      // Verify the value from schema 2 was preserved.
      expect(matches.single.playersCount, 2);

      // Old matches must not have a snapshot automatically.
      expect(matches.single.gameStateJson, isNull);

      // Verify SQLite's actual schema version.
      final versionRow = await database
          .customSelect('PRAGMA user_version')
          .getSingle();

      expect(versionRow.read<int>('user_version'), database.schemaVersion);

      // Verify the new column physically exists.
      final columns = await database
          .customSelect('PRAGMA table_info(matches)')
          .get();

      final columnNames = columns
          .map((row) => row.read<String>('name'))
          .toSet();

      expect(columnNames, contains('game_state_json'));
    },
  );

  test('the app\'s connection setup (trusted_schema off) still upgrades '
      'and fills defaults', () async {
    await database.close();
    database = AppDatabase.forTesting(
      NativeDatabase(databaseFile, setup: AppDatabase.setUpConnection),
    );

    // Opening runs the whole upgrade from schema 2 with this setup.
    expect(await database.select(database.matches).get(), hasLength(1));
    final pragmas = await database
        .customSelect(
          'SELECT (SELECT trusted_schema FROM pragma_trusted_schema) AS t, '
          '(SELECT journal_mode FROM pragma_journal_mode) AS j',
        )
        .getSingle();
    expect(pragmas.read<int>('t'), 0);
    expect(pragmas.read<String>('j'), 'wal');

    // created_at / updated_at defaults use strftime() from the schema.
    await database
        .into(database.matches)
        .insert(
          MatchesCompanion.insert(
            id: 'match-2',
            tournamentId: 'tournament-1',
            matchNumber: 2,
            status: 'pending',
          ),
        );
    final added = await (database.select(
      database.matches,
    )..where((m) => m.id.equals('match-2'))).getSingle();
    expect(added.createdAt.year, greaterThanOrEqualTo(2026));
  });

  group('interrupted upgrade', () {
    Future<Set<String>> matchColumns(sqlite.Database raw) async {
      return raw
          .select('PRAGMA table_info(matches)')
          .map((row) => row['name'] as String)
          .toSet();
    }

    test('a failing step rolls the whole upgrade back', () async {
      await database.close();

      // Make the v3 -> v4 table rebuild fail after v2 -> v3 already added
      // its column (same name as the rebuild's temporary table).
      final raw = sqlite.sqlite3.open(databaseFile.path);
      raw.execute('CREATE TABLE tmp_for_copy_tournament_players (x INTEGER)');
      raw.close();

      final failing = AppDatabase.forTesting(NativeDatabase(databaseFile));
      await expectLater(
        failing.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await failing.close();

      final check = sqlite.sqlite3.open(databaseFile.path);
      expect(check.select('PRAGMA user_version').single.values.first, 2);
      expect(await matchColumns(check), isNot(contains('game_state_json')));
      check.execute('DROP TABLE tmp_for_copy_tournament_players');
      check.close();

      // Once the cause is gone, the next open upgrades normally.
      database = AppDatabase.forTesting(NativeDatabase(databaseFile));
      final matches = await database.select(database.matches).get();
      expect(matches.single.id, 'match-1');
    });

    test('opens when a step ran but user_version was not written '
        '(audit probe P2)', () async {
      // Upgrade fully, then pretend the version write was lost.
      await database.select(database.matches).get();
      await database.customStatement('PRAGMA user_version = 2');
      await database.close();

      for (var i = 0; i < 2; i++) {
        final reopened = AppDatabase.forTesting(NativeDatabase(databaseFile));
        final matches = await reopened.select(reopened.matches).get();
        expect(matches.single.playersCount, 2);
        final version = await reopened
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.read<int>('user_version'), reopened.schemaVersion);
        await reopened.close();
      }

      // Re-running from version 1 is safe too.
      final raw = sqlite.sqlite3.open(databaseFile.path);
      raw.execute('PRAGMA user_version = 1');
      raw.close();
      database = AppDatabase.forTesting(NativeDatabase(databaseFile));
      final matches = await database.select(database.matches).get();
      expect(matches.single.matchNumber, 1);
      expect(matches.single.playersCount, 2);
    });
  });
}

/// Creates a real SQLite database using the old schema (version 2).
///
/// This intentionally does not use the current Drift table definitions.
/// It simulates a database created by the previous application version.
void _createVersion2Database(String path) {
  final oldDatabase = sqlite.sqlite3.open(path);

  try {
    oldDatabase.execute('PRAGMA foreign_keys = ON');

    oldDatabase.execute('''
      CREATE TABLE players (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL UNIQUE,
        nickname TEXT,
        avatar TEXT,
        notes TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    oldDatabase.execute('''
      CREATE TABLE tournaments (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        rounds INTEGER NOT NULL,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    oldDatabase.execute('''
      CREATE TABLE tournament_players (
        id TEXT NOT NULL,
        tournament_id TEXT NOT NULL
          REFERENCES tournaments (id),
        player_id TEXT NOT NULL
          REFERENCES players (id),
        joined_at INTEGER NOT NULL
      )
    ''');

    oldDatabase.execute('''
      CREATE TABLE matches (
        id TEXT NOT NULL PRIMARY KEY,
        tournament_id TEXT NOT NULL
          REFERENCES tournaments (id),
        match_number INTEGER NOT NULL,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        players_count INTEGER NOT NULL DEFAULT 0
      )
    ''');

    oldDatabase.execute('''
      CREATE TABLE match_players (
        id TEXT NOT NULL PRIMARY KEY,
        match_id TEXT NOT NULL
          REFERENCES matches (id),
        player_id TEXT NOT NULL
          REFERENCES players (id),
        seat INTEGER NOT NULL,
        rank INTEGER,
        points INTEGER NOT NULL DEFAULT 0,
        finished INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // Insert old tournament.
    oldDatabase.execute('''
      INSERT INTO tournaments (
        id, name, rounds, status, created_at, updated_at
      ) VALUES (
        'tournament-1',
        'Migration Tournament',
        3,
        'active',
        1760000000,
        1760000000
      )
    ''');

    // Insert old players.
    oldDatabase.execute('''
      INSERT INTO players (
        id, name, is_active, created_at, updated_at
      ) VALUES (
        'player-1',
        'Player One',
        1,
        1760000000,
        1760000000
      )
    ''');

    oldDatabase.execute('''
      INSERT INTO players (
        id, name, is_active, created_at, updated_at
      ) VALUES (
        'player-2',
        'Player Two',
        1,
        1760000000,
        1760000000
      )
    ''');

    // Insert old match with players_count = 2.
    oldDatabase.execute('''
      INSERT INTO matches (
        id,
        tournament_id,
        match_number,
        status,
        created_at,
        updated_at,
        players_count
      ) VALUES (
        'match-1',
        'tournament-1',
        1,
        'playing',
        1760000000,
        1760000000,
        2
      )
    ''');

    // Insert match participants.
    oldDatabase.execute('''
      INSERT INTO match_players (
        id, match_id, player_id, seat, points, finished
      ) VALUES (
        'match-player-1',
        'match-1',
        'player-1',
        0,
        0,
        0
      )
    ''');

    oldDatabase.execute('''
      INSERT INTO match_players (
        id, match_id, player_id, seat, points, finished
      ) VALUES (
        'match-player-2',
        'match-1',
        'player-2',
        1,
        0,
        0
      )
    ''');

    // Mark this file as a version 2 database.
    oldDatabase.execute('PRAGMA user_version = 2');
  } finally {
    oldDatabase.close();
  }
}
