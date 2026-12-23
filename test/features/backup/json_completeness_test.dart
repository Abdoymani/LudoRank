import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show TableInfo, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/backup/data/backup_restore_service.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';

/// A JSON export that lost a part of itself is refused before anything is
/// replaced, and an export from any older version of the app still comes
/// back.
///
/// `test/fixtures/exports/schema_N.json` are real exports: each was written
/// by the app's own code from when the schema was N (6 is the first that had
/// an export), from the same small tournament. Never edit them; when the
/// schema goes up, add the last export of the version before.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late File liveFile;
  late AppDatabase live;
  late BackupRestoreService service;

  AppDatabase open() => AppDatabase.forTesting(
    NativeDatabase(liveFile, setup: AppDatabase.setUpConnection),
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ludorank_json_');
    liveFile = File('${dir.path}/live.db');
    live = open();
    await live
        .into(live.players)
        .insert(
          PlayersCompanion.insert(
            id: 'mine',
            name: 'Mona',
            normalizedName: 'mona',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        );
    service = BackupRestoreService(
      database: live,
      waitForPendingSaves: () async {},
      stagingDirectory: () async => Directory('${dir.path}/staging'),
      safetyDirectory: () async => Directory('${dir.path}/safety'),
    );
  });
  tearDown(() async {
    await live.close();
    await dir.delete(recursive: true);
  });

  String fixture(int schema) =>
      File('test/fixtures/exports/schema_$schema.json').readAsStringSync();

  /// Every row of every table.
  Future<Map<String, List<Object?>>> dump(AppDatabase db) async => {
    for (final table in db.allTables)
      table.actualTableName: [
        for (final row in await db.select(table).get()) row.toString(),
      ]..sort(),
  };

  Future<File> write(Object? data) async =>
      File('${dir.path}/export.json')..writeAsStringSync(jsonEncode(data));

  Future<void> expectRefused(Object? data, String reason) async {
    await expectLater(
      service.inspect(await write(data)),
      throwsA(
        isA<RestoreFailure>().having(
          (e) => e.reason,
          'reason',
          RestoreFailureReason.damaged,
        ),
      ),
      reason: reason,
    );
  }

  /// The lists an export says it holds.
  List<String> listsOf(Map<String, dynamic> data) => [
    ...(data['counts'] as Map<String, dynamic>).keys,
  ];

  /// An export by this version of the app, with a row in every list.
  Future<String> currentExport() async {
    final source = AppDatabase.forTesting(NativeDatabase.memory());
    final restore = BackupRestoreService(
      database: source,
      waitForPendingSaves: () async {},
      stagingDirectory: () async => Directory('${dir.path}/staging0'),
      safetyDirectory: () async => Directory('${dir.path}/safety0'),
    );
    await restore.apply(
      await restore.inspect(await write(jsonDecode(fixture(13)))),
    );
    // What the newest old export does not have.
    await source
        .into(source.tournamentTeams)
        .insert(
          TournamentTeamsCompanion.insert(
            id: 'team',
            tournamentId: 't1',
            name: 'فريق',
            createdAt: DateTime(2026),
          ),
        );
    for (final (match, actions) in [('m1', 3), ('m2', 2)]) {
      for (var seq = 1; seq <= actions; seq++) {
        await source
            .into(source.matchActions)
            .insert(
              MatchActionsCompanion.insert(
                matchId: match,
                seq: seq,
                kind: 'roll',
                seat: const Value(1),
                dice: const Value(3),
              ),
            );
      }
    }
    final files = await DataExportService(
      database: source,
      waitForPendingSaves: () async {},
      outputDirectory: () async => dir,
    ).export();
    await source.close();
    final text = files.jsonFile.readAsStringSync();
    final data = jsonDecode(text) as Map<String, dynamic>;
    for (final MapEntry(:key, :value)
        in (data['counts'] as Map<String, dynamic>).entries) {
      expect(value, isPositive, reason: 'no $key in this test');
    }
    return text;
  }

  for (var schema = 6; schema <= 13; schema++) {
    test('an export from schema $schema comes back whole', () async {
      final data = jsonDecode(fixture(schema)) as Map<String, dynamic>;
      expect(data['schemaVersion'], schema);
      final preview = await service.inspect(await write(data));
      expect(preview.sourceSchemaVersion, schema);
      await service.apply(preview);

      expect((await live.select(live.players).get()).map((p) => p.name), {
        'أحمد',
        'منى',
      });
      expect(await live.select(live.matches).get(), hasLength(2));
      final seats = await live.select(live.matchPlayers).get();
      expect(seats, hasLength(4));
      expect(seats.map((s) => s.points).toList()..sort(), [0, 0, 1, 2]);
      expect(
        await live.select(live.matchPlayerStats).get(),
        hasLength(schema < 9 ? 0 : 2),
      );
    });

    test('an export from schema $schema that lost a list, and its count, is '
        'refused', () async {
      final text = fixture(schema);
      for (final key in listsOf(jsonDecode(text) as Map<String, dynamic>)) {
        final data = jsonDecode(text) as Map<String, dynamic>..remove(key);
        (data['counts'] as Map).remove(key);
        await expectRefused(data, key);
      }
    });
  }

  test('an export that lost a part is refused, whatever is left of its '
      'counts', () async {
    final before = await dump(live);
    final text = await currentExport();
    Future<void> refused(
      String reason,
      void Function(Map<String, dynamic> data, Map<String, dynamic> counts)
      change,
    ) async {
      final data = jsonDecode(text) as Map<String, dynamic>;
      change(data, data['counts'] as Map<String, dynamic>);
      await expectRefused(data, reason);
    }

    for (final (name, value) in <(String, Object?)>[
      ('empty', <String, int>{}),
      ('null', null),
      ('a list', <int>[]),
      ('a number', 5),
    ]) {
      await refused('counts: $name', (data, _) => data['counts'] = value);
    }
    await refused('no counts', (data, _) => data.remove('counts'));

    for (final key in listsOf(jsonDecode(text) as Map<String, dynamic>)) {
      final count = ((jsonDecode(text) as Map)['counts'] as Map)[key] as int;
      for (final (name, value) in <(String, Object?)>[
        ('null', null),
        ('text', '$count'),
        ('a fraction', count + 0.5),
        ('a bool', true),
        ('negative', -1),
        ('zero', 0),
        ('one too few', count - 1),
        ('one too many', count + 1),
      ]) {
        await refused('$key count: $name', (_, c) => c[key] = value);
      }
      await refused('$key: no count', (_, c) => c.remove(key));
      await refused('$key: list and count gone', (data, c) {
        data.remove(key);
        c.remove(key);
      });
      await refused('$key: list gone, count zero', (data, c) {
        data.remove(key);
        c[key] = 0;
      });
      await refused('$key: list null, count zero', (data, c) {
        data[key] = null;
        c[key] = 0;
      });
      await refused('$key: list empty, no count', (data, c) {
        data[key] = <Object?>[];
        c.remove(key);
      });
      await refused('$key: not a list', (data, c) {
        data[key] = <String, Object?>{};
        c[key] = 0;
      });
    }

    // The actions are counted inside their matches: two matches, 5 actions.
    expect((jsonDecode(text) as Map)['counts']['matchActions'], 5);
    await refused('actions counted as matches', (_, c) {
      c['matchActions'] = 2;
    });
    await refused('the actions of one match gone', (data, _) {
      (data['matchActions'] as List).removeLast();
    });
    await refused('the last action of a match gone', (data, _) {
      ((data['matchActions'] as List).first['actions'] as List).removeLast();
    });
    await refused('a match without its actions', (data, _) {
      ((data['matchActions'] as List).first as Map).remove('actions');
    });

    // Nothing was replaced, on disk either, and no safety copy was made.
    expect(await dump(live), before);
    expect(await service.safetyBackups(), isEmpty);
    await live.close();
    live = open();
    expect(await dump(live), before);
  });

  /// The rows of [list] in the file, whatever they are grouped by.
  List<Map<String, dynamic>> rowsOf(Map<String, dynamic> data, String list) =>
      (data[list] as List).cast<Map<String, dynamic>>();

  test('a row that lost a field its export always had is refused, in every '
      'schema', () async {
    final before = await dump(live);
    final exports = [
      for (var schema = 6; schema <= 13; schema++) fixture(schema),
      await currentExport(),
    ];
    for (final text in exports) {
      final whole = jsonDecode(text) as Map<String, dynamic>;
      for (final list in listsOf(whole)) {
        for (final field in rowsOf(whole, list).last.keys) {
          // Schema 8 dropped it: nothing is lost with it.
          if (list == 'tournaments' && field == 'rounds') continue;
          final data = jsonDecode(text) as Map<String, dynamic>;
          rowsOf(data, list).last.remove(field);
          await expectRefused(
            data,
            'schema ${whole['schemaVersion']}: $list without $field',
          );
        }
      }
    }
    expect(await dump(live), before);
    expect(await service.safetyBackups(), isEmpty);
    await live.close();
    live = open();
    expect(await dump(live), before);
  });

  test('a field that is null comes back null or is refused, never as another '
      'value', () async {
    final text = await currentExport();
    final whole = jsonDecode(text) as Map<String, dynamic>;
    final accepted = <String>{};
    for (final list in listsOf(whole)) {
      for (final field in rowsOf(whole, list).first.keys) {
        final data = jsonDecode(text) as Map<String, dynamic>;
        rowsOf(data, list).first[field] = null;
        try {
          await service.inspect(await write(data));
          accepted.add('$list.$field');
        } on RestoreFailure catch (e) {
          expect(e.reason, RestoreFailureReason.damaged);
        }
      }
    }
    // The columns that may be empty in the database, and only those: a
    // match that is not finished has no rank, one without a limit no limit.
    final nullable = {
      for (final (list, table) in <(String, TableInfo)>[
        ('players', live.players),
        ('tournaments', live.tournaments),
        ('tournamentTeams', live.tournamentTeams),
        ('tournamentPlayers', live.tournamentPlayers),
        ('matches', live.matches),
        ('matchPlayers', live.matchPlayers),
        ('matchPlayerStats', live.matchPlayerStats),
      ])
        for (final column in table.$columns)
          if (column.$nullable)
            '$list.${column.name.replaceAllMapped(RegExp('_(.)'), (m) => m[1]!.toUpperCase())}',
    };
    expect(accepted, nullable);
    expect(accepted, contains('matchPlayers.rank'));
  });

  test('fields that an old export never had get the value of that '
      'time', () async {
    await service.apply(
      await service.inspect(await write(jsonDecode(fixture(6)))),
    );
    for (final t in await live.select(live.tournaments).get()) {
      expect(
        (t.gameModes, t.notes, t.teamMode, t.rulesJson),
        ('fast', null, false, null),
      );
    }
    for (final m in await live.select(live.matches).get()) {
      expect(
        (m.gameMode, m.startingSeat, m.isFinal, m.seatColors),
        ('fast', 1, false, null),
      );
      expect(
        (m.limitMinutes, m.limitRounds, m.summaryJson),
        (null, null, null),
      );
    }
    for (final p in await live.select(live.matchPlayers).get()) {
      expect(p.withdrawn, isFalse);
    }
  });

  test('every list of an export has a limit and a first schema', () async {
    final data = jsonDecode(await currentExport()) as Map<String, dynamic>;
    final lists = {
      for (final MapEntry(:key, :value) in data.entries)
        if (value is List) key,
    };
    expect(listsOf(data).toSet(), lists);
    expect(JsonExportLists.firstSchema.keys.toSet(), lists);
    expect(JsonImportLimits.maxRows.keys.toSet(), lists);
  });

  test('an export of an empty app is whole', () async {
    final empty = AppDatabase.forTesting(NativeDatabase.memory());
    final files = await DataExportService(
      database: empty,
      waitForPendingSaves: () async {},
      outputDirectory: () async => dir,
    ).export();
    await empty.close();
    final preview = await service.inspect(files.jsonFile);
    expect(preview.counts.isEmpty, isTrue);
  });
}
