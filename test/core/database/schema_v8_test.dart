import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  test('schema 7 -> 8 drops tournaments.rounds and keeps the data', () async {
    final dir = await Directory.systemTemp.createTemp('ludorank_v8_');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/app.db';

    // A schema 7 database: today's tables plus the old rounds column.
    final fresh = AppDatabase.forTesting(NativeDatabase(File(path)));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    final raw = sqlite.sqlite3.open(path);
    raw.execute(
      'ALTER TABLE tournaments ADD COLUMN rounds INTEGER NOT NULL DEFAULT 5',
    );
    raw.execute(
      "INSERT INTO tournaments (id, name, status, created_at, updated_at, "
      "game_modes, rounds) VALUES ('t1', 'كأس', 'running', 0, 0, "
      "'fast,hunter', 3)",
    );
    raw.execute(
      "INSERT INTO matches (id, tournament_id, match_number, status, "
      "created_at, updated_at, players_count) "
      "VALUES ('m1', 't1', 1, 'pending', 0, 0, 2)",
    );
    raw.execute('PRAGMA user_version = 7');
    raw.close();

    final db = AppDatabase.forTesting(NativeDatabase(File(path)));
    addTearDown(db.close);

    final columns = await db
        .customSelect('PRAGMA table_info(tournaments)')
        .get();
    expect(
      columns.map((c) => c.read<String>('name')),
      isNot(contains('rounds')),
    );

    final tournament = await db.select(db.tournaments).getSingle();
    expect(tournament.name, 'كأس');
    expect(tournament.gameModes, 'fast,hunter');
    expect(await db.select(db.matches).get(), hasLength(1));
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), db.schemaVersion);
  });

  test('schema 8 -> 9 adds the match limit, log and stats table', () async {
    final dir = await Directory.systemTemp.createTemp('ludorank_v9_');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/app.db';

    final fresh = AppDatabase.forTesting(NativeDatabase(File(path)));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    final raw = sqlite.sqlite3.open(path);
    raw.execute('DROP TABLE match_player_stats');
    raw.execute('ALTER TABLE matches DROP COLUMN limit_rounds');
    raw.execute('ALTER TABLE matches DROP COLUMN limit_minutes');
    raw.execute('ALTER TABLE matches DROP COLUMN summary_json');
    raw.execute(
      "INSERT INTO tournaments (id, name, status, created_at, updated_at) "
      "VALUES ('t1', 'كأس', 'running', 0, 0)",
    );
    raw.execute(
      "INSERT INTO matches (id, tournament_id, match_number, status, "
      "created_at, updated_at, players_count) "
      "VALUES ('m1', 't1', 1, 'finished', 0, 0, 2)",
    );
    raw.execute('PRAGMA user_version = 8');
    raw.close();

    final db = AppDatabase.forTesting(NativeDatabase(File(path)));
    addTearDown(db.close);

    final match = await db.select(db.matches).getSingle();
    expect(match.limitRounds, isNull);
    expect(match.limitMinutes, isNull);
    expect(match.summaryJson, isNull);
    expect(await db.select(db.matchPlayerStats).get(), isEmpty);
  });

  test('schema 9 -> 10 adds the starting seat; old matches start with '
      'seat 1', () async {
    final dir = await Directory.systemTemp.createTemp('ludorank_v10_');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/app.db';

    final fresh = AppDatabase.forTesting(NativeDatabase(File(path)));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    final raw = sqlite.sqlite3.open(path);
    raw.execute('ALTER TABLE matches DROP COLUMN starting_seat');
    raw.execute(
      "INSERT INTO tournaments (id, name, status, created_at, updated_at) "
      "VALUES ('t1', 'كأس', 'running', 0, 0)",
    );
    raw.execute(
      "INSERT INTO matches (id, tournament_id, match_number, status, "
      "created_at, updated_at, players_count) "
      "VALUES ('m1', 't1', 1, 'playing', 0, 0, 4)",
    );
    raw.execute('PRAGMA user_version = 9');
    raw.close();

    final db = AppDatabase.forTesting(NativeDatabase(File(path)));
    addTearDown(db.close);

    final match = await db.select(db.matches).getSingle();
    expect(match.startingSeat, 1);
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), db.schemaVersion);
  });

  test(
    'schema 10 -> 11 adds the final flag; no old match is a final',
    () async {
      final dir = await Directory.systemTemp.createTemp('ludorank_v11_');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/app.db';

      final fresh = AppDatabase.forTesting(NativeDatabase(File(path)));
      await fresh.customSelect('SELECT 1').get();
      await fresh.close();
      final raw = sqlite.sqlite3.open(path);
      raw.execute('ALTER TABLE matches DROP COLUMN is_final');
      raw.execute(
        "INSERT INTO tournaments (id, name, status, created_at, updated_at) "
        "VALUES ('t1', 'كأس', 'running', 0, 0)",
      );
      raw.execute(
        "INSERT INTO matches (id, tournament_id, match_number, status, "
        "created_at, updated_at, players_count) "
        "VALUES ('m1', 't1', 1, 'finished', 0, 0, 2)",
      );
      raw.execute('PRAGMA user_version = 10');
      raw.close();

      final db = AppDatabase.forTesting(NativeDatabase(File(path)));
      addTearDown(db.close);

      final match = await db.select(db.matches).getSingle();
      expect(match.isFinal, isFalse);
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), db.schemaVersion);
    },
  );

  test(
    'schema 11 -> 12 adds tournament notes and withdrawal; nobody withdrew',
    () async {
      final dir = await Directory.systemTemp.createTemp('ludorank_v12_');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/app.db';

      final fresh = AppDatabase.forTesting(NativeDatabase(File(path)));
      await fresh.customSelect('SELECT 1').get();
      await fresh.close();
      final raw = sqlite.sqlite3.open(path);
      raw.execute('ALTER TABLE tournaments DROP COLUMN notes');
      raw.execute('ALTER TABLE match_players DROP COLUMN withdrawn');
      raw.execute(
        "INSERT INTO tournaments (id, name, status, created_at, updated_at) "
        "VALUES ('t1', 'كأس', 'running', 0, 0)",
      );
      raw.execute(
        "INSERT INTO players (id, name, normalized_name, created_at, "
        "updated_at) VALUES ('p1', 'علي', 'علي', 0, 0)",
      );
      raw.execute(
        "INSERT INTO matches (id, tournament_id, match_number, status, "
        "created_at, updated_at, players_count) "
        "VALUES ('m1', 't1', 1, 'finished', 0, 0, 2)",
      );
      raw.execute(
        "INSERT INTO match_players (id, match_id, player_id, seat, rank, "
        "points, finished) VALUES ('mp1', 'm1', 'p1', 1, 1, 2, 1)",
      );
      raw.execute('PRAGMA user_version = 11');
      raw.close();

      final db = AppDatabase.forTesting(NativeDatabase(File(path)));
      addTearDown(db.close);

      final tournament = await db.select(db.tournaments).getSingle();
      expect(tournament.notes, isNull);
      final row = await db.select(db.matchPlayers).getSingle();
      expect(row.withdrawn, isFalse);
      expect(row.points, 2);
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), db.schemaVersion);
    },
  );
}
