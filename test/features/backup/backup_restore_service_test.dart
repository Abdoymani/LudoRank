import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/backup/data/backup_restore_service.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

final _now = DateTime.utc(2026, 11, 29, 20, 15, 0);

Future<void> _addPlayer(AppDatabase db, String id, String name) {
  return db
      .into(db.players)
      .insert(
        PlayersCompanion.insert(
          id: id,
          name: name,
          normalizedName: name.toLowerCase(),
          createdAt: _now,
          updatedAt: _now,
        ),
      );
}

/// Two players, one tournament with them, one finished and one playing
/// match.
Future<void> _seedBackup(AppDatabase db) async {
  await _addPlayer(db, 'p1', 'Ahmed');
  await _addPlayer(db, 'p2', 'Ali');
  await db
      .into(db.tournaments)
      .insert(
        TournamentsCompanion.insert(
          id: 't1',
          name: 'Cup',
          status: 'running',
          createdAt: _now,
          updatedAt: _now,
          gameModes: const Value('fast,hunter'),
        ),
      );
  for (final player in ['p1', 'p2']) {
    await db
        .into(db.tournamentPlayers)
        .insert(
          TournamentPlayersCompanion.insert(
            id: 'tp-$player',
            tournamentId: 't1',
            playerId: player,
            joinedAt: Value(_now),
          ),
        );
  }
  for (final (id, number, status) in [
    ('m1', 1, 'finished'),
    ('m2', 2, 'playing'),
  ]) {
    await db
        .into(db.matches)
        .insert(
          MatchesCompanion.insert(
            id: id,
            tournamentId: 't1',
            matchNumber: number,
            status: status,
            playersCount: const Value(2),
            createdAt: Value(_now),
            updatedAt: Value(_now),
            gameMode: const Value('hunter'),
            // The playing match started with seat 2.
            startingSeat: Value(status == 'playing' ? 2 : 1),
            gameStateJson: Value(status == 'playing' ? '{"saved":1}' : null),
          ),
        );
    for (final (seat, player) in [(1, 'p1'), (2, 'p2')]) {
      final finished = status == 'finished';
      await db
          .into(db.matchPlayers)
          .insert(
            MatchPlayersCompanion.insert(
              id: '$id-$player',
              matchId: id,
              playerId: player,
              seat: seat,
              rank: Value(finished ? seat : null),
              points: Value(finished && seat == 1 ? 2 : 0),
              finished: Value(finished && seat == 1),
            ),
          );
    }
  }
}

Future<Map<String, List<Map<String, Object?>>>> _dump(AppDatabase db) async {
  return {
    for (final table in [
      'players',
      'tournaments',
      'tournament_players',
      'matches',
      'match_players',
    ])
      table: (await db.customSelect('SELECT * FROM $table ORDER BY id').get())
          .map((row) => row.data)
          .toList(),
  };
}

void main() {
  late Directory dir;
  late AppDatabase source;
  late AppDatabase live;
  late BackupRestoreService service;
  late DataExport export;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ludorank_restore_');

    // The backup: made by the export from another database.
    source = AppDatabase.forTesting(
      NativeDatabase(File('${dir.path}/source.db')),
    );
    await _seedBackup(source);
    export = await DataExportService(
      database: source,
      waitForPendingSaves: () async {},
      outputDirectory: () async => Directory('${dir.path}/out'),
      now: () => _now,
    ).export();

    // The app's own data: one other player.
    live = AppDatabase.forTesting(
      NativeDatabase(
        File('${dir.path}/live.db'),
        setup: (raw) => raw.execute('PRAGMA journal_mode = WAL'),
      ),
    );
    await _addPlayer(live, 'other', 'Mona');

    service = BackupRestoreService(
      database: live,
      waitForPendingSaves: () async {},
      stagingDirectory: () async => Directory('${dir.path}/staging'),
      safetyDirectory: () async => Directory('${dir.path}/safety'),
      now: () => _now,
    );
  });

  tearDown(() async {
    await source.close();
    await live.close();
    await dir.delete(recursive: true);
  });

  test(
    'a .db backup is checked and summarised without touching the data',
    () async {
      final before = await _dump(live);

      final preview = await service.inspect(export.databaseFile);

      expect(preview.fromJson, isFalse);
      expect(preview.sourceSchemaVersion, live.schemaVersion);
      expect(preview.counts.players, 2);
      expect(preview.counts.tournaments, 1);
      expect(preview.counts.matches, 2);
      expect(preview.counts.finishedMatches, 1);
      expect(preview.currentCounts.players, 1);
      expect(preview.currentCounts.matches, 0);
      // The date comes from the export's file name.
      expect(preview.createdAt, _now.toLocal());
      expect(await _dump(live), before);
    },
  );

  test('restoring a .db replaces every table and keeps the old data', () async {
    final preview = await service.inspect(export.databaseFile);
    final safety = await service.apply(preview);

    expect(await _dump(live), await _dump(source));
    expect(await preview.stagingFile.exists(), isFalse);

    // The data from before is kept and can be restored again.
    expect(await safety.exists(), isTrue);
    expect(await service.safetyBackups(), [
      isA<File>().having((f) => f.path, 'path', safety.path),
    ]);
    final undo = await service.inspect(safety);
    expect(undo.counts.players, 1);
    await service.apply(undo);
    final players = await live.select(live.players).get();
    expect(players.map((p) => p.name), ['Mona']);
  });

  test('a JSON backup restores the same data as the .db', () async {
    final preview = await service.inspect(export.jsonFile);
    expect(preview.fromJson, isTrue);
    expect(preview.createdAt, _now.toLocal());

    await service.apply(preview);

    expect(await _dump(live), await _dump(source));
  });

  test('an older JSON export without game modes restores as Fast', () async {
    final data =
        jsonDecode(await export.jsonFile.readAsString())
            as Map<String, dynamic>;
    data['schemaVersion'] = 6;
    for (final t in data['tournaments'] as List) {
      (t as Map).remove('gameModes');
    }
    for (final m in data['matches'] as List) {
      (m as Map).remove('gameMode');
    }
    final old = File('${dir.path}/old.json')
      ..writeAsStringSync(jsonEncode(data));

    await service.apply(await service.inspect(old));

    final tournament = await live.select(live.tournaments).getSingle();
    expect(tournament.gameModes, 'fast');
    final matches = await live.select(live.matches).get();
    expect(matches.map((m) => m.gameMode), ['fast', 'fast']);
  });

  test('the starting seat survives a backup, and older exports without '
      'it restore as seat 1', () async {
    await service.apply(await service.inspect(export.jsonFile));
    final restored = await (live.select(
      live.matches,
    )..orderBy([(m) => OrderingTerm.asc(m.matchNumber)])).get();
    expect(restored.map((m) => m.startingSeat), [1, 2]);

    final data =
        jsonDecode(await export.jsonFile.readAsString())
            as Map<String, dynamic>;
    data['schemaVersion'] = 9;
    for (final m in data['matches'] as List) {
      (m as Map).remove('startingSeat');
    }
    final old = File('${dir.path}/old9.json')
      ..writeAsStringSync(jsonEncode(data));

    await service.apply(await service.inspect(old));

    final matches = await live.select(live.matches).get();
    expect(matches.map((m) => m.startingSeat), [1, 1]);
    // Exports before schema 11 had no finals.
    expect(matches.map((m) => m.isFinal), [false, false]);
  });

  test('exports before schema 12 restore with no notes and nobody '
      'withdrawn', () async {
    final data =
        jsonDecode(await export.jsonFile.readAsString())
            as Map<String, dynamic>;
    data['schemaVersion'] = 11;
    for (final t in data['tournaments'] as List) {
      (t as Map).remove('notes');
    }
    for (final mp in data['matchPlayers'] as List) {
      (mp as Map).remove('withdrawn');
    }
    final old = File('${dir.path}/old11.json')
      ..writeAsStringSync(jsonEncode(data));

    await service.apply(await service.inspect(old));

    final tournament = await live.select(live.tournaments).getSingle();
    expect(tournament.notes, isNull);
    final rows = await live.select(live.matchPlayers).get();
    expect(rows, isNotEmpty);
    expect(rows.every((r) => !r.withdrawn), isTrue);
  });

  test('tournament notes and archived players survive a JSON export and '
      'its restore', () async {
    await source.customStatement(
      "UPDATE tournaments SET notes = 'القواعد: 6 بتطلّع' WHERE id = 't1'",
    );
    await source.customStatement(
      "UPDATE players SET is_active = 0 WHERE id = 'p2'",
    );
    final withNotes = await DataExportService(
      database: source,
      waitForPendingSaves: () async {},
      outputDirectory: () async => Directory('${dir.path}/out2'),
      now: () => _now,
    ).export();

    final data =
        jsonDecode(await withNotes.jsonFile.readAsString())
            as Map<String, dynamic>;
    final exported = (data['tournaments'] as List).single as Map;
    expect(exported['notes'], 'القواعد: 6 بتطلّع');
    final archived = (data['players'] as List).firstWhere(
      (p) => (p as Map)['id'] == 'p2',
    );
    expect((archived as Map)['isActive'], isFalse);

    await service.apply(await service.inspect(withNotes.jsonFile));

    final tournament = await live.select(live.tournaments).getSingle();
    expect(tournament.notes, 'القواعد: 6 بتطلّع');
    final players = await live.select(live.players).get();
    expect(
      {for (final p in players) p.id: p.isActive},
      {'p1': true, 'p2': false},
    );
  });

  test('an older .db is upgraded by the normal migrations', () async {
    // Schema 6: no game_modes / game_mode columns yet.
    final oldFile = File('${dir.path}/old.db');
    final raw = sqlite.sqlite3.open(export.databaseFile.path);
    raw.execute('VACUUM INTO ?', [oldFile.path]);
    raw.close();
    final old = sqlite.sqlite3.open(oldFile.path);
    old.execute('ALTER TABLE tournaments DROP COLUMN game_modes');
    old.execute('ALTER TABLE matches DROP COLUMN game_mode');
    old.execute('PRAGMA user_version = 6');
    old.close();

    final preview = await service.inspect(oldFile);
    expect(preview.sourceSchemaVersion, 6);
    await service.apply(preview);

    final tournament = await live.select(live.tournaments).getSingle();
    expect(tournament.gameModes, 'fast');
    expect(await live.select(live.matchPlayers).get(), hasLength(4));
  });

  test('a backup from a newer app version is refused', () async {
    final newer = sqlite.sqlite3.open(export.databaseFile.path);
    newer.execute('PRAGMA user_version = 99');
    newer.close();

    await expectLater(
      service.inspect(export.databaseFile),
      throwsA(
        isA<RestoreFailure>().having(
          (e) => e.reason,
          'reason',
          RestoreFailureReason.newerVersion,
        ),
      ),
    );

    final data =
        jsonDecode(await export.jsonFile.readAsString())
            as Map<String, dynamic>;
    data['schemaVersion'] = 99;
    final json = File('${dir.path}/newer.json')
      ..writeAsStringSync(jsonEncode(data));
    await expectLater(
      service.inspect(json),
      throwsA(
        isA<RestoreFailure>().having(
          (e) => e.reason,
          'reason',
          RestoreFailureReason.newerVersion,
        ),
      ),
    );
  });

  test('files that are not LudoRank backups are refused', () async {
    Future<RestoreFailureReason> reasonFor(File file) async {
      try {
        await service.inspect(file);
      } on RestoreFailure catch (e) {
        return e.reason;
      }
      fail('accepted ${file.path}');
    }

    final text = File('${dir.path}/notes.db')..writeAsStringSync('hello');
    expect(await reasonFor(text), RestoreFailureReason.notABackup);

    final otherJson = File('${dir.path}/other.json')
      ..writeAsStringSync('{"format": "something-else"}');
    expect(await reasonFor(otherJson), RestoreFailureReason.notABackup);

    final otherDb = File('${dir.path}/other.db');
    sqlite.sqlite3.open(otherDb.path)
      ..execute('CREATE TABLE notes (id INTEGER)')
      ..execute('PRAGMA user_version = 3')
      ..close();
    expect(await reasonFor(otherDb), RestoreFailureReason.notABackup);

    final brokenJson = File('${dir.path}/broken.json')
      ..writeAsStringSync('{"format": "ludorank-export", "schemaVersion": 7,');
    expect(await reasonFor(brokenJson), RestoreFailureReason.damaged);

    // A JSON whose match points at a tournament that is not in it.
    final data =
        jsonDecode(await export.jsonFile.readAsString())
            as Map<String, dynamic>;
    (data['tournaments'] as List).clear();
    (data['tournamentPlayers'] as List).clear();
    final orphan = File('${dir.path}/orphan.json')
      ..writeAsStringSync(jsonEncode(data));
    expect(await reasonFor(orphan), RestoreFailureReason.damaged);

    // A cut .db file.
    final bytes = await export.databaseFile.readAsBytes();
    final cut = File('${dir.path}/cut.db')
      ..writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
    final reason = await reasonFor(cut);
    expect(
      reason,
      anyOf(RestoreFailureReason.damaged, RestoreFailureReason.unreadable),
    );

    expect(await live.select(live.players).get(), hasLength(1));
  });

  test('a restore that fails half-way changes nothing', () async {
    final before = await _dump(live);
    final preview = await service.inspect(export.databaseFile);

    // Break the checked copy after the check: the insert of the last
    // table fails after the others were already replaced.
    final staging = sqlite.sqlite3.open(preview.stagingFile.path);
    staging.execute('DROP TABLE match_players');
    staging.close();

    await expectLater(
      service.apply(preview),
      throwsA(
        isA<RestoreFailure>().having(
          (e) => e.reason,
          'reason',
          RestoreFailureReason.applyFailed,
        ),
      ),
    );

    expect(await _dump(live), before);
    // The app can still use its database (the backup was detached).
    await _addPlayer(live, 'new', 'Sara');
    expect(await live.select(live.players).get(), hasLength(2));
  });

  test('only the newest safety copies are kept', () async {
    var minute = 0;
    final rotating = BackupRestoreService(
      database: live,
      waitForPendingSaves: () async {},
      stagingDirectory: () async => Directory('${dir.path}/staging'),
      safetyDirectory: () async => Directory('${dir.path}/safety'),
      now: () => _now.add(Duration(minutes: minute++)),
    );

    for (var i = 0; i < 5; i++) {
      await rotating.apply(await rotating.inspect(export.databaseFile));
    }

    final kept = await rotating.safetyBackups();
    expect(kept, hasLength(BackupRestoreService.keepSafetyBackups));
    expect(
      BackupRestoreService.safetyBackupDate(kept.first),
      _now.add(const Duration(minutes: 4)).toLocal(),
    );
  });

  test('a preview that is discarded leaves no copy behind', () async {
    final preview = await service.inspect(export.databaseFile);
    await service.discard(preview);
    expect(await preview.stagingFile.exists(), isFalse);
  });

  test('a weekly copy is saved when due, and the last 3 are kept', () async {
    var now = _now;
    final weekly = BackupRestoreService(
      database: live,
      waitForPendingSaves: () async {},
      stagingDirectory: () async => Directory('${dir.path}/staging'),
      safetyDirectory: () async => Directory('${dir.path}/safety'),
      now: () => now,
    );

    final first = await weekly.weeklyBackupIfDue();
    expect(first, isA<File>());

    now = _now.add(const Duration(days: 3));
    expect(await weekly.weeklyBackupIfDue(), isNull, reason: 'not a week');

    for (final days in [7, 14, 21]) {
      now = _now.add(Duration(days: days));
      expect(await weekly.weeklyBackupIfDue(), isA<File>());
    }

    final kept = await weekly.weeklyBackups();
    expect(kept, hasLength(BackupRestoreService.keepWeeklyBackups));
    expect(
      BackupRestoreService.safetyBackupDate(kept.first),
      _now.add(const Duration(days: 21)).toLocal(),
    );
    expect(await weekly.safetyBackups(), isEmpty);

    // A weekly copy restores like any backup.
    final preview = await weekly.inspect(kept.last);
    expect(preview.counts.players, 1);
    await weekly.discard(preview);
  });

  test('no weekly copy while there is no data', () async {
    final empty = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(empty.close);
    final weekly = BackupRestoreService(
      database: empty,
      waitForPendingSaves: () async {},
      stagingDirectory: () async => Directory('${dir.path}/staging'),
      safetyDirectory: () async => Directory('${dir.path}/empty'),
      now: () => _now,
    );
    expect(await weekly.weeklyBackupIfDue(), isNull);
  });
}
