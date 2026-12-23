import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/backup/data/backup_restore_service.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../core/database/generated/schema.dart';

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

  BackupRestoreService serviceFor(AppDatabase db) => BackupRestoreService(
    database: db,
    waitForPendingSaves: () async {},
    stagingDirectory: () async => Directory('${dir.path}/staging'),
    safetyDirectory: () async => Directory('${dir.path}/safety'),
    now: () => _now,
  );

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

    // The app's own data: one other player, on a connection set up like
    // the app's (WAL, trusted_schema off).
    live = AppDatabase.forTesting(
      NativeDatabase(
        File('${dir.path}/live.db'),
        setup: AppDatabase.setUpConnection,
      ),
    );
    await _addPlayer(live, 'other', 'Mona');

    service = serviceFor(live);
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

  group('schema 14 data', () {
    const newTables = ['tournament_teams', 'match_actions'];

    Future<Map<String, Object?>> dumpAll(AppDatabase db) async => {
      ...await _dump(db),
      for (final table in newTables)
        table: [
          for (final row
              in await db
                  .customSelect('SELECT * FROM $table ORDER BY 1, 2')
                  .get())
            row.data,
        ],
    };

    Future<DataExport> exportWithNewData() async {
      await source.batch((batch) {
        batch.insertAll(source.tournamentTeams, [
          for (final id in ['a', 'b'])
            TournamentTeamsCompanion.insert(
              id: 'team-$id',
              tournamentId: 't1',
              name: 'فريق $id',
              createdAt: _now,
            ),
        ]);
        batch.insertAll(source.matchActions, [
          for (final match in ['m2', 'm1']) ...[
            MatchActionsCompanion.insert(
              matchId: match,
              seq: 1,
              kind: 'roll',
              seat: const Value(2),
              dice: const Value(6),
              playSeconds: const Value(4),
            ),
            MatchActionsCompanion.insert(
              matchId: match,
              seq: 2,
              kind: 'move',
              seat: const Value(2),
              move: const Value('[1,1]'),
              automatic: const Value(true),
            ),
            MatchActionsCompanion.insert(
              matchId: match,
              seq: 3,
              kind: 'withdraw',
              seat: const Value(1),
              playSeconds: const Value(9),
            ),
            MatchActionsCompanion.insert(
              matchId: match,
              seq: 4,
              kind: 'limit_end',
            ),
          ],
        ]);
      });
      await source.customStatement(
        "UPDATE tournaments SET team_mode = 1, rules_json = '{\"a\":1}'",
      );
      await source.customStatement(
        "UPDATE tournament_players SET team_id = 'team-a'",
      );
      await source.customStatement(
        "UPDATE match_players SET team_id = 'team-b'",
      );
      await source.customStatement(
        "UPDATE matches SET initial_state_json = '{}', engine_version = 1",
      );
      return DataExportService(
        database: source,
        waitForPendingSaves: () async {},
        outputDirectory: () async => Directory('${dir.path}/out14'),
        now: () => _now,
      ).export();
    }

    for (final kind in ['.db', 'JSON']) {
      test('survives a $kind backup and its restore', () async {
        final files = await exportWithNewData();
        final file = kind == 'JSON' ? files.jsonFile : files.databaseFile;

        // Twice: the second restore replaces rows of the new tables too.
        await service.apply(await service.inspect(file));
        await service.apply(await service.inspect(file));

        final expected = await dumpAll(source);
        for (final table in newTables) {
          expect(expected[table], isNotEmpty, reason: table);
        }
        expect(await dumpAll(live), expected);
      });
    }

    test('a damaged number in a recording stops neither the matches nor '
        'the JSON backup; one in a match is still an error', () async {
      await exportWithNewData();
      for (final sql in [
        "UPDATE matches SET engine_version = 'bad' WHERE id = 'm1'",
        "UPDATE matches SET engine_version = x'00' WHERE id = 'm2'",
        for (final column in ['seq', 'seat', 'dice', 'play_seconds'])
          "UPDATE match_actions SET $column = 'bad' "
              "WHERE match_id = 'm1' AND seq = 1",
      ]) {
        await source.customStatement(sql);
      }

      final matches = await source.matchDao.getAllMatches();
      expect(matches.map((m) => m.engineVersion), [-1, -1]);
      final files = await DataExportService(
        database: source,
        waitForPendingSaves: () async {},
        outputDirectory: () async => Directory('${dir.path}/damaged'),
        now: () => _now,
      ).export();
      await service.apply(await service.inspect(files.jsonFile));
      Future<Object> dump(AppDatabase db) async => [
        for (final rows in (await _dump(db)).values)
          for (final row in rows) {...row}..remove('engine_version'),
      ];
      expect(await dump(live), await dump(source));

      await source.customStatement(
        "UPDATE matches SET players_count = 'bad' WHERE id = 'm1'",
      );
      await expectLater(source.matchDao.getAllMatches(), throwsFormatException);
    });

    test('an export from schema 13 restores without teams, rules or '
        'recordings', () async {
      final data =
          jsonDecode(await export.jsonFile.readAsString())
              as Map<String, dynamic>;
      data['schemaVersion'] = 13;
      data.remove('tournamentTeams');
      data.remove('matchActions');
      (data['counts'] as Map)
        ..remove('tournamentTeams')
        ..remove('matchActions');
      for (final (list, fields) in [
        ('tournaments', ['teamMode', 'rulesJson']),
        ('tournamentPlayers', ['teamId']),
        ('matches', ['initialStateJson', 'engineVersion']),
        ('matchPlayers', ['teamId']),
      ]) {
        for (final row in data[list] as List) {
          for (final field in fields) {
            expect((row as Map).containsKey(field), isTrue, reason: field);
            row.remove(field);
          }
        }
      }
      final old = File('${dir.path}/old13.json')
        ..writeAsStringSync(jsonEncode(data));

      final preview = await service.inspect(old);
      expect(preview.sourceSchemaVersion, 13);
      await service.apply(preview);

      expect(await dumpAll(live), await dumpAll(source));
    });

    test('an export that lost an action or a team is refused', () async {
      final files = await exportWithNewData();
      for (final change in <void Function(Map<String, dynamic>)>[
        (data) =>
            (((data['matchActions'] as List).first as Map)['actions'] as List)
                .removeLast(),
        (data) => data.remove('matchActions'),
        (data) => data.remove('tournamentTeams'),
      ]) {
        final data =
            jsonDecode(await files.jsonFile.readAsString())
                as Map<String, dynamic>;
        change(data);
        final file = File('${dir.path}/incomplete.json')
          ..writeAsStringSync(jsonEncode(data));
        await expectLater(
          service.inspect(file),
          throwsA(
            isA<RestoreFailure>().having(
              (e) => e.reason,
              'reason',
              RestoreFailureReason.damaged,
            ),
          ),
        );
      }
    });

    test('an action of another shape is refused as damaged', () async {
      final files = await exportWithNewData();
      for (final broken in [
        [1, 'roll'],
        ['1', 'roll', 1, 6, null, false, 0],
        'roll',
      ]) {
        final data =
            jsonDecode(await files.jsonFile.readAsString())
                as Map<String, dynamic>;
        (((data['matchActions'] as List).first as Map)['actions'] as List)[0] =
            broken;
        final file = File('${dir.path}/broken.json')
          ..writeAsStringSync(jsonEncode(data));
        await expectLater(
          service.inspect(file),
          throwsA(
            isA<RestoreFailure>().having(
              (f) => f.reason,
              'reason',
              RestoreFailureReason.damaged,
            ),
          ),
        );
      }
    });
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

  test('restores that fail keep every older safety copy, and the data after '
      'the database is opened again', () async {
    // Three undo copies, each with other data.
    for (final name in ['one', 'two', 'three']) {
      await _addPlayer(live, name, name);
      await service.apply(await service.inspect(export.databaseFile));
    }
    Future<List<String>> copies() async => [
      for (final file in await service.safetyBackups()) file.path,
    ];
    final kept = await copies();
    expect(kept, hasLength(BackupRestoreService.keepSafetyBackups));
    final before = await _dump(live);

    // The last table refuses its rows, after the others were replaced.
    await live.customStatement(
      'CREATE TRIGGER fail BEFORE INSERT ON match_player_stats '
      "BEGIN SELECT RAISE(ABORT, 'fail'); END",
    );
    await source.customStatement(
      "INSERT INTO match_player_stats (match_id, player_id) VALUES ('m1', 'p1')",
    );
    final withStats = File('${dir.path}/with-stats.db');
    await source.customStatement('VACUUM INTO ?', [withStats.path]);
    final preview = await service.inspect(withStats);
    for (var i = 0; i < 3; i++) {
      await expectLater(service.apply(preview), throwsA(isA<RestoreFailure>()));
    }
    expect(await copies(), kept);

    await live.customStatement('DROP TRIGGER fail');
    await live.close();
    live = AppDatabase.forTesting(
      NativeDatabase(
        File('${dir.path}/live.db'),
        setup: AppDatabase.setUpConnection,
      ),
    );
    expect(await _dump(live), before);
    expect(await live.customSelect('PRAGMA foreign_key_check').get(), isEmpty);

    // The same restore works once the cause is gone.
    final retry = serviceFor(live);
    await retry.apply(await retry.inspect(withStats));
    expect(await _dump(live), await _dump(source));
  });

  test('a restore that worked says so even when the old copies cannot be '
      'listed', () async {
    // The folder can be read until the data is replaced.
    var reads = 0;
    final broken = BackupRestoreService(
      database: live,
      waitForPendingSaves: () async {},
      stagingDirectory: () async => Directory('${dir.path}/staging'),
      safetyDirectory: () async {
        final replaced = (await live.select(live.players).get()).length == 2;
        if (replaced) {
          reads++;
          throw const FileSystemException('unreadable');
        }
        return Directory('${dir.path}/safety');
      },
      now: () => _now,
    );
    final preview = await broken.inspect(export.databaseFile);
    final safety = await broken.apply(preview);
    expect(reads, 1);
    expect(await safety.exists(), isTrue);
    expect(await _dump(live), await _dump(source));
    expect(await preview.stagingFile.exists(), isFalse);
  });

  test('a JSON export with a list missing or cut short is refused', () async {
    final before = await _dump(live);
    final text = await export.jsonFile.readAsString();
    for (final key in ['tournamentPlayers', 'matches', 'matchPlayers']) {
      for (final (how, change) in <(String, void Function(Map))>[
        ('missing', (data) => data.remove(key)),
        ('null', (data) => data[key] = null),
        ('cut short', (data) => (data[key] as List).removeLast()),
        (
          'missing, no counts',
          (data) => data
            ..remove(key)
            ..remove('counts'),
        ),
      ]) {
        final data = jsonDecode(text) as Map<String, dynamic>;
        change(data);
        final file = File('${dir.path}/incomplete.json')
          ..writeAsStringSync(jsonEncode(data));
        await expectLater(
          service.inspect(file),
          throwsA(
            isA<RestoreFailure>().having(
              (e) => e.reason,
              'reason',
              RestoreFailureReason.damaged,
            ),
          ),
          reason: '$key $how',
        );
      }
    }
    expect(await _dump(live), before);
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

  group('after the device clock is set back', () {
    // Copies dated after the corrected time (0 to 3 of them), then one
    // more restore: its safety copy must be kept, be the newest, and undo
    // that restore.
    for (final later in [0, 1, 2, 3]) {
      test('with $later later-dated copies, undo uses the new copy', () async {
        var now = _now.add(const Duration(days: 30));
        final clocked = BackupRestoreService(
          database: live,
          waitForPendingSaves: () async {},
          stagingDirectory: () async => Directory('${dir.path}/staging'),
          safetyDirectory: () async => Directory('${dir.path}/safety'),
          now: () => now,
        );
        for (var i = 0; i < later; i++) {
          now = now.add(const Duration(minutes: 1));
          await clocked.apply(await clocked.inspect(export.databaseFile));
        }

        // Something only the current data has.
        await _addPlayer(live, 'marker', 'Sara');
        final withMarker = await _dump(live);

        now = _now; // set back
        final returned = await clocked.apply(
          await clocked.inspect(export.databaseFile),
        );

        expect(await returned.exists(), isTrue);
        final copies = await clocked.safetyBackups();
        expect(copies.first.path, returned.path);
        expect(
          copies,
          hasLength(
            later + 1 > BackupRestoreService.keepSafetyBackups
                ? BackupRestoreService.keepSafetyBackups
                : later + 1,
          ),
        );
        expect(BackupRestoreService.safetyBackupDate(returned), _now.toLocal());

        // Undo: restore the copy the button offers.
        await clocked.apply(await clocked.inspect(copies.first));
        expect(await _dump(live), withMarker);
      });
    }

    test('older copy names (no number) still list, after new ones', () async {
      final safety = Directory('${dir.path}/safety');
      await safety.create(recursive: true);
      final legacy = File('${safety.path}/before-restore-20991231235959.db');
      await File(export.databaseFile.path).copy(legacy.path);

      final returned = await service.apply(
        await service.inspect(export.databaseFile),
      );
      final copies = await service.safetyBackups();
      expect(copies.map((f) => f.path), [returned.path, legacy.path]);
      expect(
        BackupRestoreService.safetyBackupDate(legacy),
        DateTime.utc(2099, 12, 31, 23, 59, 59).toLocal(),
      );
    });

    test('a weekly copy dated in the future does not block the next', () async {
      var now = _now.add(const Duration(days: 30));
      final weekly = BackupRestoreService(
        database: live,
        waitForPendingSaves: () async {},
        stagingDirectory: () async => Directory('${dir.path}/staging'),
        safetyDirectory: () async => Directory('${dir.path}/safety'),
        now: () => now,
      );
      expect(await weekly.weeklyBackupIfDue(), isA<File>());

      now = _now; // set back
      final fresh = await weekly.weeklyBackupIfDue();
      expect(fresh, isA<File>());
      expect((await weekly.weeklyBackups()).first.path, fresh!.path);
      expect(await weekly.weeklyBackupIfDue(), isNull, reason: 'now current');
    });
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

  group('size limits for the app\'s own copies', () {
    /// Makes the live data much bigger than the export, so its safety
    /// copy is over a limit the small export is under.
    Future<void> growLive() async {
      await live.batch((batch) {
        batch.insertAll(live.players, [
          for (var i = 0; i < 2000; i++)
            PlayersCompanion.insert(
              id: 'big$i',
              name: 'Player number $i ${'x' * 60}',
              normalizedName: 'player number $i',
              createdAt: _now,
              updatedAt: _now,
            ),
        ]);
      });
    }

    BackupRestoreService withCaps({int? picked, int? appCopy}) =>
        BackupRestoreService(
          database: live,
          waitForPendingSaves: () async {},
          stagingDirectory: () async => Directory('${dir.path}/staging'),
          safetyDirectory: () async => Directory('${dir.path}/safety'),
          now: () => _now,
          maxPickedBytes: picked,
          maxAppCopyBytesForTest: appCopy,
        );

    Matcher failsWith(RestoreFailureReason reason) => throwsA(
      isA<RestoreFailure>().having((e) => e.reason, 'reason', reason),
    );

    test('the real limits: 256 MB for a picked file, 1 GiB for the app\'s '
        'own copies', () {
      expect(BackupRestoreService.maxFileBytes, 256 * 1024 * 1024);
      expect(BackupRestoreService.maxAppCopyBytes, 1024 * 1024 * 1024);
    });

    test('a safety copy over the picked-file limit still undoes the '
        'restore', () async {
      await growLive();
      final original = await _dump(live);
      // The export fits; the current data's copy will not.
      final limit = await export.databaseFile.length();
      final service = withCaps(picked: limit);

      final safety = await service.apply(
        await service.inspect(export.databaseFile),
      );
      expect(await safety.length(), greaterThan(limit));
      expect(await _dump(live), await _dump(source));

      // The same file picked from anywhere else is a picked file
      // (copied before the undo below writes a new safety copy).
      final copied = await safety.copy(
        '${dir.path}/picked-${safety.uri.pathSegments.last}',
      );
      await expectLater(
        service.inspect(copied),
        failsWith(RestoreFailureReason.tooLarge),
      );

      // The undo button passes the safety copy to inspect().
      final undo = await service.inspect(safety);
      expect(undo.counts.players, 2001);
      await service.apply(undo);
      expect(await _dump(live), original);
    });

    test('a link in the safety folder to a big file is not the app\'s '
        'own copy', () async {
      await growLive();
      final limit = await export.databaseFile.length();
      final service = withCaps(picked: limit);
      final outside = File('${dir.path}/elsewhere.db');
      await live.customStatement('VACUUM INTO ?', [outside.path]);
      final safetyDir = Directory('${dir.path}/safety')..createSync();
      final link = Link(
        '${safetyDir.path}/${BackupRestoreService.weeklyPrefix}'
        '20261101000000.db',
      )..createSync(outside.path);

      expect(await service.isAppCopy(File(link.path)), isFalse);
      await expectLater(
        service.inspect(File(link.path)),
        failsWith(RestoreFailureReason.tooLarge),
      );
    });

    test('a picked file over the limit is still refused', () async {
      final service = withCaps(picked: await export.databaseFile.length() - 1);
      await expectLater(
        service.inspect(export.databaseFile),
        failsWith(RestoreFailureReason.tooLarge),
      );
    });

    test('a weekly copy over the picked-file limit restores', () async {
      await growLive();
      final original = await _dump(live);
      final limit = await export.databaseFile.length();
      final service = withCaps(picked: limit);

      final weekly = (await service.weeklyBackupIfDue())!;
      expect(await weekly.length(), greaterThan(limit));
      expect(await service.isAppCopy(weekly), isTrue);

      await service.apply(await service.inspect(export.databaseFile));
      await service.apply(await service.inspect(weekly));
      expect(await _dump(live), original);
    });

    test('a restore whose safety copy could not be restored does not '
        'start, and the older copies stay', () async {
      // A first restore, with the real limits, leaves one safety copy.
      final first = withCaps();
      final kept = await first.apply(await first.inspect(export.databaseFile));
      await growLive();
      final before = await _dump(live);

      final service = withCaps(appCopy: await export.databaseFile.length());
      final preview = await service.inspect(export.databaseFile);
      RestoreFailure? failure;
      try {
        await service.apply(preview);
      } on RestoreFailure catch (e) {
        failure = e;
      }
      expect(failure?.reason, RestoreFailureReason.currentTooLarge);
      expect(failure!.message, contains('بياناتك الحالية زي ما هي'));
      expect(await _dump(live), before);
      expect((await service.safetyBackups()).map((f) => f.path), [kept.path]);
      expect(Directory('${dir.path}/safety').listSync().map((e) => e.path), [
        kept.path,
      ], reason: 'no unfinished copy is left behind');
      await service.discard(preview);

      // Same for the weekly copy: none is kept, the error is reported.
      await expectLater(
        service.weeklyBackupIfDue(),
        failsWith(RestoreFailureReason.currentTooLarge),
      );
      expect(await service.weeklyBackups(), isEmpty);
    });
  });

  test('a .db with text that cannot be read is refused, and nothing '
      'changes', () async {
    final before = await _dump(live);
    for (final (table, column) in [
      ('tournaments', 'name'),
      ('matches', 'game_state_json'),
    ]) {
      final file = await export.databaseFile.copy('${dir.path}/$table.db');
      final raw = sqlite.sqlite3.open(file.path);
      raw.execute(
        "UPDATE $table SET $column = CAST(x'41ff42' AS TEXT) "
        "WHERE id = (SELECT min(id) FROM $table)",
      );
      // SQLite itself sees nothing wrong with it.
      expect(raw.select('PRAGMA integrity_check').single.values, ['ok']);
      raw.close();

      await expectLater(
        service.inspect(file),
        throwsA(
          isA<RestoreFailure>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.damaged,
          ),
        ),
        reason: '$table.$column',
      );
      expect(await _dump(live), before);
    }
  });

  group('which files of a new export can be restored', () {
    void grow(File file, int length) => file.openSync(mode: FileMode.append)
      ..truncateSync(length)
      ..closeSync();

    test('both, and nothing is left behind or changed', () async {
      final before = await _dump(live);
      expect(await service.restorableFiles(export), (
        database: true,
        json: true,
      ));
      expect(await _dump(live), before);
      final staging = Directory('${dir.path}/staging');
      expect(staging.listSync(recursive: true).whereType<File>(), isEmpty);
    });

    test('while a restore waits for an answer: it still restores what it '
        'showed', () async {
      final expected = await _dump(source);
      final preview = await service.inspect(export.databaseFile);
      final newer = await DataExportService(
        database: live,
        waitForPendingSaves: () async {},
        outputDirectory: () async => Directory('${dir.path}/live-export'),
        now: () => _now,
      ).export();
      await service.restorableFiles(newer);
      await service.apply(preview);
      expect(await _dump(live), expected);
    });

    test('only the .db when the JSON is too big', () async {
      grow(export.jsonFile, JsonImportLimits.maxBytes + 1);
      expect(await service.restorableFiles(export), (
        database: true,
        json: false,
      ));
    });

    test('only the JSON when the .db is too big or damaged', () async {
      final smallLimit = BackupRestoreService(
        database: live,
        waitForPendingSaves: () async {},
        stagingDirectory: () async => Directory('${dir.path}/staging'),
        safetyDirectory: () async => Directory('${dir.path}/safety'),
        maxPickedBytes: await export.jsonFile.length(),
      );
      expect(await smallLimit.restorableFiles(export), (
        database: false,
        json: true,
      ));
      final raw = sqlite.sqlite3.open(export.databaseFile.path);
      raw.execute("UPDATE matches SET engine_version = 'bad'");
      raw.close();
      expect(await service.restorableFiles(export), (
        database: false,
        json: true,
      ));
    });

    test('neither when both are damaged', () async {
      await export.databaseFile.writeAsString('x');
      await export.jsonFile.writeAsString('{"format":');
      expect(await service.restorableFiles(export), (
        database: false,
        json: false,
      ));
    });
  });

  group('hardening', () {
    Future<RestoreFailure> failureFor(File file) async {
      try {
        final preview = await service.inspect(file);
        await service.discard(preview);
      } on RestoreFailure catch (e) {
        return e;
      }
      fail('accepted ${file.path}');
    }

    /// A copy of the real export with [sql] run on it.
    File tampered(String name, List<String> sql) {
      final file = File('${dir.path}/$name.db');
      final raw = sqlite.sqlite3.open(export.databaseFile.path);
      raw.execute('VACUUM INTO ?', [file.path]);
      raw.close();
      final db = sqlite.sqlite3.open(file.path);
      for (final statement in sql) {
        db.execute(statement);
      }
      db.close();
      return file;
    }

    test('a .db with a trigger, a view, a virtual table or another table '
        'is refused and nothing changes', () async {
      final before = await _dump(live);
      final files = [
        tampered('trigger', [
          'CREATE TRIGGER t_wipe AFTER INSERT ON players '
              'BEGIN DELETE FROM matches; END',
        ]),
        tampered('view', ['CREATE VIEW v_players AS SELECT * FROM players']),
        tampered('unknown', ['CREATE TABLE extra (id INTEGER PRIMARY KEY)']),
        tampered('index_on_unknown', [
          'CREATE TABLE extra (id INTEGER, x TEXT)',
          'CREATE INDEX idx_extra ON extra (x)',
        ]),
      ];

      // fts5 and rtree are in the SQLite the tests use; skip if not.
      final probe = sqlite.sqlite3.openInMemory();
      String? module;
      for (final candidate in ['fts5(body)', 'rtree(id, a, b)']) {
        try {
          probe.execute('CREATE VIRTUAL TABLE probe USING $candidate');
          module = candidate;
          break;
        } on sqlite.SqliteException {
          continue;
        }
      }
      probe.close();
      if (module != null) {
        files.add(
          tampered('virtual', ['CREATE VIRTUAL TABLE notes USING $module']),
        );
      } else {
        markTestSkipped('no fts5 or rtree here: virtual table not tried');
      }

      for (final file in files) {
        final failure = await failureFor(file);
        expect(
          failure.reason,
          RestoreFailureReason.unexpectedContent,
          reason: file.path,
        );
        expect(failure.message, contains('عشان الأمان'));
        expect(
          File('${dir.path}/staging/restore/staging.db').existsSync(),
          isFalse,
        );
      }
      expect(await _dump(live), before);
      expect(await service.safetyBackups(), isEmpty);
    });

    test('a virtual table is refused whatever its name or SQL text', () async {
      final before = await _dump(live);
      // Each made as a normal virtual table, then renamed in
      // sqlite_master (writable_schema) the way a hand-made file could.
      File renamed(String file, String module, String name, String sql) =>
          tampered(file, [
            'CREATE VIRTUAL TABLE zz USING $module',
            'PRAGMA writable_schema = ON',
            "UPDATE sqlite_master SET name = '$name', tbl_name = '$name', "
                "sql = '$sql' WHERE name = 'zz'",
            'PRAGMA writable_schema = OFF',
          ]);
      final files = [
        renamed(
          'dbstat_sqlite_zz',
          'dbstat',
          'sqlite_zz',
          'CREATE VIRTUAL TABLE sqlite_zz USING dbstat',
        ),
        renamed(
          'double_space',
          'dbstat',
          'sqlite_zz',
          'CREATE  VIRTUAL TABLE sqlite_zz USING dbstat',
        ),
        renamed(
          'new_line',
          'dbstat',
          'sqlite_zz',
          'CREATE\nVIRTUAL TABLE sqlite_zz USING dbstat',
        ),
        // A name on the list of SQLite's own tables.
        renamed(
          'stat1',
          'dbstat',
          'sqlite_stat1',
          'CREATE VIRTUAL TABLE sqlite_stat1 USING dbstat',
        ),
        renamed(
          'fts5_sqlite_zz',
          'fts5(body)',
          'sqlite_zz',
          'CREATE  VIRTUAL TABLE sqlite_zz USING fts5(body)',
        ),
        // sqlite_master says it has pages and the name is allowed; SQLite
        // still knows it is virtual (pragma_table_list).
        tampered('fake_rootpage', [
          'CREATE VIRTUAL TABLE zz USING dbstat',
          'PRAGMA writable_schema = ON',
          "UPDATE sqlite_master SET name = 'sqlite_stat1', tbl_name = "
              "'sqlite_stat1', rootpage = 2, sql = 'CREATE VIRTUAL TABLE "
              "sqlite_stat1 USING dbstat' WHERE name = 'zz'",
          'PRAGMA writable_schema = OFF',
        ]),
        // A stored table whose name starts with sqlite_ but is not one of
        // SQLite's own.
        tampered('stored_sqlite_zz', [
          'CREATE TABLE zz (id INTEGER)',
          'PRAGMA writable_schema = ON',
          "UPDATE sqlite_master SET name = 'sqlite_zz', tbl_name = "
              "'sqlite_zz', sql = 'CREATE TABLE sqlite_zz (id INTEGER)' "
              "WHERE name = 'zz'",
          'PRAGMA writable_schema = OFF',
        ]),
      ];

      for (final file in files) {
        final failure = await failureFor(file);
        expect(
          failure.reason,
          RestoreFailureReason.unexpectedContent,
          reason: '${file.path}: ${failure.cause}',
        );
        expect(
          File('${dir.path}/staging/restore/staging.db').existsSync(),
          isFalse,
        );
      }
      expect(await _dump(live), before);
      expect(await service.safetyBackups(), isEmpty);
    });

    test(
      'after the upgrade, columns and value types must be the app\'s',
      () async {
        final before = await _dump(live);
        final files = {
          'extra_column': tampered('extra_column', [
            'ALTER TABLE players ADD COLUMN extra TEXT',
          ]),
          'missing_column': tampered('missing_column', [
            'ALTER TABLE players DROP COLUMN notes',
          ]),
          'text_in_integer': tampered('text_in_integer', [
            "UPDATE match_players SET points = 'abc' WHERE id = 'm1-p1'",
          ]),
          'text_date': tampered('text_date', [
            "UPDATE players SET created_at = '2026-11-29' WHERE id = 'p1'",
          ]),
          'blob_in_text': tampered('blob_in_text', [
            "UPDATE players SET name = x'00ff' WHERE id = 'p1'",
          ]),
        };

        for (final MapEntry(key: name, value: file) in files.entries) {
          final failure = await failureFor(file);
          expect(
            failure.reason,
            RestoreFailureReason.incompatibleData,
            reason: '$name: ${failure.cause}',
          );
          expect(failure.message, contains('مش بالشكل اللي التطبيق بيعمله'));
          expect(
            File('${dir.path}/staging/restore/staging.db').existsSync(),
            isFalse,
          );
        }
        expect(await _dump(live), before);
        expect(await service.safetyBackups(), isEmpty);
      },
    );

    test(
      'an empty database of every old schema passes the column check',
      () async {
        final verifier = SchemaVerifier(GeneratedHelper());
        for (final version in GeneratedHelper.versions) {
          final schema = await verifier.schemaAt(version);
          final file = File('${dir.path}/schema_$version.db');
          schema.rawDatabase.execute('PRAGMA user_version = $version');
          schema.rawDatabase.execute('VACUUM INTO ?', [file.path]);
          schema.close();

          final preview = await service.inspect(file);
          expect(preview.sourceSchemaVersion, version);
          expect(preview.counts.isEmpty, isTrue);
          await service.discard(preview);
        }
      },
    );

    test('every table in drift_schemas/ (and schema 1) is allowed', () {
      final allowed = service.allowedTableNames;
      final files = Directory('drift_schemas')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList();
      expect(files, isNotEmpty);
      for (final file in files) {
        final schema = jsonDecode(file.readAsStringSync()) as Map;
        for (final entity in schema['entities'] as List) {
          final type = (entity as Map)['type'];
          // A view or trigger in an old schema would make its backups
          // fail the check.
          expect(['table', 'index'], contains(type), reason: file.path);
          if (type == 'table') {
            final name = (entity['data'] as Map)['name'] as String;
            expect(allowed, contains(name), reason: '${file.path}: $name');
          }
        }
      }
      // Schema 1 has no snapshot: the same five tables as schema 2
      // (matches without players_count), see _createVersion1Database.
      expect(
        allowed,
        containsAll([
          'players',
          'tournaments',
          'tournament_players',
          'matches',
          'match_players',
        ]),
      );
    });

    test('a schema 1 .db still restores', () async {
      final file = File('${dir.path}/v1.db');
      _createVersion1Database(file.path);

      final preview = await service.inspect(file);
      expect(preview.sourceSchemaVersion, 1);
      expect(preview.counts.players, 2);
      expect(preview.counts.matches, 1);
      await service.apply(preview);

      final matches = await live.select(live.matches).get();
      expect(matches.single.playersCount, 2);
      expect(await live.select(live.players).get(), hasLength(2));
    });

    test('a JSON export over a list limit is refused', () async {
      final before = await _dump(live);
      final data =
          jsonDecode(await export.jsonFile.readAsString())
              as Map<String, dynamic>;
      final limit = JsonImportLimits.maxRows['players']!;
      data['players'] = List.filled(limit + 1, <String, Object?>{});
      final big = File('${dir.path}/many.json')
        ..writeAsStringSync(jsonEncode(data));

      final failure = await failureFor(big);
      expect(failure.reason, RestoreFailureReason.tooManyRows);
      expect(await _dump(live), before);
    });

    test('a JSON list at its limit restores, one more is refused', () async {
      BackupRestoreService withLimits(Map<String, int> limits) =>
          BackupRestoreService(
            database: live,
            waitForPendingSaves: () async {},
            stagingDirectory: () async => Directory('${dir.path}/staging'),
            safetyDirectory: () async => Directory('${dir.path}/safety'),
            now: () => _now,
            jsonRowLimits: limits,
          );
      final before = await _dump(live);

      // The export has 4 match players.
      final atLimit = withLimits({
        ...JsonImportLimits.maxRows,
        'matchPlayers': 4,
      });
      await atLimit.discard(await atLimit.inspect(export.jsonFile));

      final overLimit = withLimits({
        ...JsonImportLimits.maxRows,
        'matchPlayers': 3,
      });
      await expectLater(
        overLimit.inspect(export.jsonFile),
        throwsA(
          isA<RestoreFailure>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.tooManyRows,
          ),
        ),
      );

      // A list without a limit is never read, in release builds too.
      final noLimit = withLimits(
        {...JsonImportLimits.maxRows}..remove('matchPlayerStats'),
      );
      await expectLater(
        noLimit.inspect(export.jsonFile),
        throwsA(isA<RestoreFailure>()),
      );
      expect(await _dump(live), before);
    });

    test('a JSON file over its size limit is refused before it is read', () {
      final big = File('${dir.path}/huge.json')..writeAsStringSync('{');
      final handle = big.openSync(mode: FileMode.append);
      handle.truncateSync(JsonImportLimits.maxBytes + 1);
      handle.closeSync();
      // Smaller than the .db limit, so the JSON one is what refuses it.
      expect(
        JsonImportLimits.maxBytes,
        lessThan(BackupRestoreService.maxFileBytes),
      );

      return expectLater(
        failureFor(big),
        completion(
          isA<RestoreFailure>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.tooLarge,
          ),
        ),
      );
    });

    test('an index on an expression or a partial index is refused, '
        "unless it is the app's own", () async {
      final before = await _dump(live);
      final files = {
        'expression': tampered('expression_index', [
          'CREATE INDEX idx_lower_name ON players (lower(name))',
        ]),
        'partial': tampered('partial_index', [
          "CREATE INDEX idx_some ON players (name) WHERE name <> ''",
        ]),
        // Same name as one of the app's indexes, other SQL.
        'renamed': tampered('renamed_expression_index', [
          'DROP INDEX idx_matches_tournament',
          'CREATE INDEX idx_matches_tournament ON matches '
              '(abs(match_number))',
        ]),
      };
      for (final MapEntry(key: name, value: file) in files.entries) {
        final failure = await failureFor(file);
        expect(
          failure.reason,
          RestoreFailureReason.unexpectedContent,
          reason: '$name: ${failure.cause}',
        );
        expect(
          failure.cause.toString(),
          contains(name == 'partial' ? 'partial index' : 'expression index'),
          reason: name,
        );
      }
      expect(await _dump(live), before);

      // A plain extra index on an app table is still fine.
      final plain = tampered('plain_index', [
        'CREATE INDEX idx_extra_name ON players (name)',
      ]);
      await service.discard(await service.inspect(plain));
    });

    test('the backup is opened read-only with query_only on', () {
      final raw = SourceDatabaseCheck.openReadOnly(export.databaseFile.path);
      try {
        expect(raw.select('PRAGMA query_only').first.values.first, 1);
        expect(raw.select('PRAGMA trusted_schema').first.values.first, 0);
        expect(
          () => raw.execute("DELETE FROM players WHERE id = 'p1'"),
          throwsA(isA<sqlite.SqliteException>()),
        );
      } finally {
        raw.close();
      }
    });

    test('a .db over 256 MB is refused before it is opened', () {
      expect(BackupRestoreService.maxFileBytes, 256 * 1024 * 1024);
      final big = File('${dir.path}/huge.db')
        ..writeAsBytesSync(utf8.encode('SQLite format 3\x00'));
      final handle = big.openSync(mode: FileMode.append);
      handle.truncateSync(BackupRestoreService.maxFileBytes + 1);
      handle.closeSync();

      return expectLater(
        failureFor(big),
        completion(
          isA<RestoreFailure>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.tooLarge,
          ),
        ),
      );
    });

    test('a large but legal JSON export restores', () async {
      final data =
          jsonDecode(await export.jsonFile.readAsString())
              as Map<String, dynamic>;
      Map<String, dynamic> first(String key) =>
          Map<String, dynamic>.from((data[key] as List).first as Map);

      const players = 3000;
      const matches = 3000;
      final player = first('players');
      final tournamentPlayer = first('tournamentPlayers');
      final match = first('matches');
      final matchPlayer = first('matchPlayers');

      data['players'] = [
        for (var i = 0; i < players; i++)
          {...player, 'id': 'p$i', 'name': 'P $i', 'normalizedName': 'p $i'},
      ];
      data['tournamentPlayers'] = [
        for (var i = 0; i < players; i++)
          {...tournamentPlayer, 'id': 'tp$i', 'playerId': 'p$i'},
      ];
      data['matches'] = [
        for (var i = 0; i < matches; i++)
          {...match, 'id': 'm$i', 'matchNumber': i + 1},
      ];
      data['matchPlayers'] = [
        for (var i = 0; i < matches; i++)
          for (var seat = 1; seat <= 4; seat++)
            {
              ...matchPlayer,
              'id': 'mp$i-$seat',
              'matchId': 'm$i',
              'playerId': 'p${(i + seat) % players}',
              'seat': seat,
            },
      ];
      data['matchPlayerStats'] = <Object?>[];
      final counts = data['counts'] as Map<String, dynamic>;
      for (final key in counts.keys) {
        counts[key] = (data[key] as List).length;
      }
      final file = File('${dir.path}/large.json')
        ..writeAsStringSync(jsonEncode(data));

      final preview = await service.inspect(file);
      expect(preview.counts.players, players);
      expect(preview.counts.matches, matches);
      await service.apply(preview);
      expect(
        await live.select(live.matchPlayers).get(),
        hasLength(4 * matches),
      );
    });
  });
}

/// A database as schema 1 made it: schema 2 without matches.players_count
/// (see database_migration_test.dart).
void _createVersion1Database(String path) {
  final db = sqlite.sqlite3.open(path);
  try {
    db.execute(
      'CREATE TABLE players (id TEXT NOT NULL PRIMARY KEY, '
      'name TEXT NOT NULL UNIQUE, nickname TEXT, avatar TEXT, notes TEXT, '
      'is_active INTEGER NOT NULL DEFAULT 1, created_at INTEGER NOT NULL, '
      'updated_at INTEGER NOT NULL)',
    );
    db.execute(
      'CREATE TABLE tournaments (id TEXT NOT NULL PRIMARY KEY, '
      'name TEXT NOT NULL, rounds INTEGER NOT NULL, status TEXT NOT NULL, '
      'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    );
    db.execute(
      'CREATE TABLE tournament_players (id TEXT NOT NULL, '
      'tournament_id TEXT NOT NULL REFERENCES tournaments (id), '
      'player_id TEXT NOT NULL REFERENCES players (id), '
      'joined_at INTEGER NOT NULL)',
    );
    db.execute(
      'CREATE TABLE matches (id TEXT NOT NULL PRIMARY KEY, '
      'tournament_id TEXT NOT NULL REFERENCES tournaments (id), '
      'match_number INTEGER NOT NULL, status TEXT NOT NULL, '
      'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    );
    db.execute(
      'CREATE TABLE match_players (id TEXT NOT NULL PRIMARY KEY, '
      'match_id TEXT NOT NULL REFERENCES matches (id), '
      'player_id TEXT NOT NULL REFERENCES players (id), '
      'seat INTEGER NOT NULL, rank INTEGER, '
      'points INTEGER NOT NULL DEFAULT 0, '
      'finished INTEGER NOT NULL DEFAULT 0)',
    );
    db.execute(
      "INSERT INTO tournaments VALUES ('t-1', 'Old Cup', 3, 'active', "
      '1760000000, 1760000000)',
    );
    for (final id in ['p-1', 'p-2']) {
      db.execute(
        "INSERT INTO players (id, name, created_at, updated_at) VALUES "
        "('$id', 'Player $id', 1760000000, 1760000000)",
      );
      db.execute(
        "INSERT INTO tournament_players VALUES ('tp-$id', 't-1', '$id', "
        '1760000000)',
      );
    }
    db.execute(
      "INSERT INTO matches VALUES ('m-1', 't-1', 1, 'playing', "
      '1760000000, 1760000000)',
    );
    db.execute(
      "INSERT INTO match_players (id, match_id, player_id, seat) VALUES "
      "('mp-1', 'm-1', 'p-1', 0), ('mp-2', 'm-1', 'p-2', 1)",
    );
    db.execute('PRAGMA user_version = 1');
  } finally {
    db.close();
  }
}
