// Upgrades of real-shaped schema 6-13 databases to the current schema.
// Schemas 6 and 7 still have tournaments.rounds and no tournaments.notes:
// the 7 -> 8 rebuild must not try to copy the new column.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Builds a database shaped like schema [version] (6..13) from today's
/// fresh schema by removing what later versions added.
Future<String> _oldDb(Directory dir, int version) async {
  final path = '${dir.path}/v$version.db';
  final fresh = AppDatabase.forTesting(NativeDatabase(File(path)));
  await fresh.customSelect('SELECT 1').get();
  await fresh.close();
  final raw = sqlite.sqlite3.open(path);
  raw.execute('DROP TABLE match_actions');
  raw.execute('ALTER TABLE tournaments DROP COLUMN team_mode');
  raw.execute('ALTER TABLE tournaments DROP COLUMN rules_json');
  raw.execute('ALTER TABLE tournament_players DROP COLUMN team_id');
  raw.execute('ALTER TABLE match_players DROP COLUMN team_id');
  raw.execute('ALTER TABLE matches DROP COLUMN initial_state_json');
  raw.execute('ALTER TABLE matches DROP COLUMN engine_version');
  raw.execute('DROP TABLE tournament_teams');
  if (version < 13) raw.execute('ALTER TABLE matches DROP COLUMN seat_colors');
  if (version < 12) {
    raw.execute('ALTER TABLE tournaments DROP COLUMN notes');
    raw.execute('ALTER TABLE match_players DROP COLUMN withdrawn');
  }
  if (version < 11) raw.execute('ALTER TABLE matches DROP COLUMN is_final');
  if (version < 10) {
    raw.execute('ALTER TABLE matches DROP COLUMN starting_seat');
  }
  if (version < 9) {
    raw.execute('DROP TABLE match_player_stats');
    raw.execute('ALTER TABLE matches DROP COLUMN limit_rounds');
    raw.execute('ALTER TABLE matches DROP COLUMN limit_minutes');
    raw.execute('ALTER TABLE matches DROP COLUMN summary_json');
  }
  if (version < 8) {
    raw.execute(
      'ALTER TABLE tournaments ADD COLUMN rounds INTEGER NOT NULL DEFAULT 0',
    );
  }
  if (version < 7) {
    raw.execute('ALTER TABLE tournaments DROP COLUMN game_modes');
    raw.execute('ALTER TABLE matches DROP COLUMN game_mode');
  }
  raw.execute(
    "INSERT INTO tournaments (id, name, status, created_at, updated_at"
    "${version < 8 ? ', rounds' : ''}) "
    "VALUES ('t1', 'Cup', 'finished', 1, 2${version < 8 ? ', 3' : ''})",
  );
  for (final p in ['p1', 'p2']) {
    raw.execute(
      "INSERT INTO players (id, name, normalized_name, created_at, "
      "updated_at) VALUES ('$p', '$p', '$p', 0, 0)",
    );
    raw.execute(
      "INSERT INTO tournament_players (id, tournament_id, player_id, "
      "joined_at) VALUES ('tp$p', 't1', '$p', 0)",
    );
  }
  raw.execute(
    "INSERT INTO matches (id, tournament_id, match_number, status, "
    "created_at, updated_at, players_count) "
    "VALUES ('m1', 't1', 1, 'finished', 0, 0, 2)",
  );
  raw.execute(
    "INSERT INTO match_players (id, match_id, player_id, seat, rank, points, "
    "finished) VALUES ('mp1', 'm1', 'p1', 1, 1, 3, 1), "
    "('mp2', 'm1', 'p2', 2, 2, 1, 1)",
  );
  raw.execute('PRAGMA user_version = $version');
  raw.close();
  return path;
}

void main() {
  for (final version in [6, 7, 8, 9, 10, 11, 12, 13]) {
    test('schema $version upgrade keeps data and adds new columns', () async {
      final dir = await Directory.systemTemp.createTemp('ludorank_v12_');
      addTearDown(() => dir.delete(recursive: true));
      final path = await _oldDb(dir, version);

      final db = AppDatabase.forTesting(NativeDatabase(File(path)));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();

      final t = await db.select(db.tournaments).getSingle();
      expect(t.name, 'Cup');
      expect(t.notes, isNull);
      final mps = await db.select(db.matchPlayers).get();
      expect(mps, hasLength(2));
      expect(mps.every((r) => r.withdrawn == false), isTrue);
      expect(mps.map((r) => r.points).toSet(), {3, 1});
      final cols =
          (await db.customSelect('PRAGMA table_info(match_players)').get())
              .where((r) => r.read<String>('name') == 'withdrawn')
              .single;
      expect(cols.read<int>('notnull'), 1);
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
      final v = await db.customSelect('PRAGMA user_version').getSingle();
      expect(v.read<int>('user_version'), db.schemaVersion);
      final m = await db.select(db.matches).getSingle();
      expect(m.seatColors, isNull, reason: 'old matches keep green/blue');
    });
  }

  test('schema 11 -> 12 re-run (user_version lost) is idempotent', () async {
    final dir = await Directory.systemTemp.createTemp('ludorank_v12_');
    addTearDown(() => dir.delete(recursive: true));
    final path = await _oldDb(dir, 11);
    var db = AppDatabase.forTesting(NativeDatabase(File(path)));
    await db.customStatement(
      "UPDATE tournaments SET notes = 'hello' WHERE id = 't1'",
    );
    await db.customStatement(
      "UPDATE match_players SET withdrawn = 1 WHERE id = 'mp2'",
    );
    await db.customStatement('PRAGMA user_version = 11');
    await db.close();
    db = AppDatabase.forTesting(NativeDatabase(File(path)));
    addTearDown(db.close);
    expect((await db.select(db.tournaments).getSingle()).notes, 'hello');
    final mp2 = await (db.select(
      db.matchPlayers,
    )..where((r) => r.id.equals('mp2'))).getSingle();
    expect(mp2.withdrawn, isTrue);
  });

  for (final version in [8, 11, 12, 13]) {
    test('schema $version upgrade table_info equals a fresh install', () async {
      final dir = await Directory.systemTemp.createTemp('ludorank_v12_');
      addTearDown(() => dir.delete(recursive: true));
      final path = await _oldDb(dir, version);
      final db = AppDatabase.forTesting(NativeDatabase(File(path)));
      addTearDown(db.close);
      final fresh = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(fresh.close);
      for (final table in [
        'players',
        'tournaments',
        'tournament_teams',
        'tournament_players',
        'matches',
        'match_players',
        'match_player_stats',
        'match_actions',
      ]) {
        Future<List<String>> info(AppDatabase d) async => [
          for (final r
              in await d.customSelect('PRAGMA table_info("$table")').get())
            '${r.data}',
        ];
        expect(await info(db), await info(fresh), reason: table);
      }
    });
  }
}
