import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';
import 'package:ludo_rank/features/backup/data/match_actions_json.dart';
import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';

part 'json_import_rules.dart';
part 'restore_result.dart';
part 'source_database_check.dart';

/// Reads a backup file (the .db or .json that [DataExportService] writes)
/// back into the app.
///
/// Safety, step by step:
/// 1. [inspect] never touches the live data. The file is copied into the
///    app's own folder, checked (type from its content, size, SQLite
///    integrity, tables, schema version: newer than this app is refused,
///    older is upgraded with the normal migrations) and counted.
///    A .db (at most [maxFileBytes] when the user picked it,
///    [maxAppCopyBytes] for the app's own safety and weekly copies, see
///    [isAppCopy]) is checked in a background isolate
///    ([SourceDatabaseCheck]): opened read-only and query_only, with
///    SQLite's schema code locked down ([hardenConnection]), and refused
///    when it has triggers, views, virtual tables, tables the app never
///    made ([allowedTableNames], [sqliteInternalTableNames]) or indexes on
///    an expression or partial ones that are not the app's ([appIndexSql]). The same check runs again on the copy
///    that is restored, since the file could change between the two.
///    A JSON export has its own size and row limits ([JsonImportLimits]).
///    After the upgrade, every table must have exactly the columns of a
///    fresh install (name, type, not null, key) and every value the type
///    of its column; otherwise it is refused.
/// 2. [apply] first saves the current data to [safetyDirectory]
///    (the newest [keepSafetyBackups] are kept). That copy must itself be
///    restorable (at most [maxAppCopyBytes]); otherwise nothing is changed
///    and the older copies stay. Then it replaces every table
///    in ONE transaction: either all of the backup is in, or nothing
///    changed.
class BackupRestoreService {
  /// The biggest .db accepted from a file the user picked. A JSON export
  /// has its own, smaller limit ([JsonImportLimits.maxBytes]). A recorded
  /// match takes about 37 KB, so this holds about 7,000 of them.
  static const int maxFileBytes = 256 * 1024 * 1024;

  /// The biggest .db accepted when it is a copy the app made itself (a
  /// safety copy before a restore, or a weekly copy) in its own private
  /// folder ([isAppCopy]). Bigger than [maxFileBytes], so a user whose data
  /// grew past it can still undo a restore; every other check still
  /// runs on it. [apply] refuses to start when the safety copy it just
  /// made is bigger than this, so a restore can always be undone.
  static const int maxAppCopyBytes = 1024 * 1024 * 1024;

  /// Tables that older schemas had and the current one does not, so a
  /// backup from those versions is not refused. Empty today: every table
  /// schema 1 to 14 ever had is still in Drift's schema (the test
  /// "every table in drift_schemas/ is allowed" checks this). When a
  /// table is dropped or renamed, add its old name here.
  static const Set<String> legacyTableNames = {};

  /// The app's tables a backup may have: the ones now and the
  /// [legacyTableNames]. SQLite's own are in [sqliteInternalTableNames].
  Set<String> get allowedTableNames => {
    for (final table in _database.allTables) table.actualTableName,
    ...legacyTableNames,
  };

  /// SQLite's own tables that a normal database can have (AUTOINCREMENT
  /// and ANALYZE). Exact names: any other sqlite_* table is refused.
  /// (Indexes SQLite makes for UNIQUE / PRIMARY KEY are named
  /// sqlite_autoindex_*, and are allowed only on [allowedTableNames].)
  static const Set<String> sqliteInternalTableNames = {
    'sqlite_sequence',
    'sqlite_stat1',
    'sqlite_stat2',
    'sqlite_stat3',
    'sqlite_stat4',
  };

  /// Locks down a connection to a file from outside before anything is
  /// read from it: functions and virtual tables in its schema may not do
  /// anything outside it (trusted_schema), damaged pages are caught
  /// early (cell_size_check), and the file is read normally, not mapped
  /// into memory (mmap_size).
  static void hardenConnection(sqlite.Database raw) {
    raw.execute('PRAGMA trusted_schema = OFF');
    raw.execute('PRAGMA cell_size_check = ON');
    raw.execute('PRAGMA mmap_size = 0');
  }

  static const int keepSafetyBackups = 3;

  static const String safetyPrefix = 'before-restore-';

  /// The automatic weekly copies, in the same folder as the safety ones.
  static const String weeklyPrefix = 'weekly-';

  static const int keepWeeklyBackups = 3;

  static const Duration weeklyEvery = Duration(days: 7);

  final AppDatabase _database;

  final Future<void> Function() _waitForPendingSaves;

  /// A private folder for the checked copy.
  final Future<Directory> Function() _stagingDirectory;

  /// Where the copy of the current data is kept before a restore.
  final Future<Directory> Function() _safetyDirectory;

  final DateTime Function() _now;

  /// The most rows in each JSON list ([JsonImportLimits.maxRows] unless a
  /// test passes smaller ones).
  final Map<String, int> _jsonRowLimits;

  /// [maxFileBytes] and [maxAppCopyBytes], unless a test passes smaller
  /// ones.
  final int _maxPickedBytes;
  final int _maxAppCopyBytes;

  BackupRestoreService({
    required AppDatabase database,
    required Future<void> Function() waitForPendingSaves,
    required Future<Directory> Function() stagingDirectory,
    required Future<Directory> Function() safetyDirectory,
    DateTime Function()? now,
    @visibleForTesting Map<String, int>? jsonRowLimits,
    @visibleForTesting int? maxPickedBytes,
    @visibleForTesting int? maxAppCopyBytesForTest,
  }) : _database = database,
       _waitForPendingSaves = waitForPendingSaves,
       _stagingDirectory = stagingDirectory,
       _safetyDirectory = safetyDirectory,
       _now = now ?? DateTime.now,
       _jsonRowLimits = jsonRowLimits ?? JsonImportLimits.maxRows,
       _maxPickedBytes = maxPickedBytes ?? maxFileBytes,
       _maxAppCopyBytes = maxAppCopyBytesForTest ?? maxAppCopyBytes;

  /// Tables in parent-first order (insert order; delete runs backwards).
  List<TableInfo> _tablesOf(AppDatabase db) => [
    db.players,
    db.tournaments,
    db.tournamentTeams,
    db.tournamentPlayers,
    db.matches,
    db.matchPlayers,
    db.matchPlayerStats,
    db.matchActions,
  ];

  /// Opens a copy made from a backup (the staging file), with the same
  /// lock-down as the backup itself, in a background isolate: the checks
  /// read all of it, which would freeze the screen for seconds.
  static AppDatabase _openCopy(File file) => AppDatabase.forTesting(
    NativeDatabase.createInBackground(file, setup: hardenConnection),
  );

  // ==========================================================
  // INSPECT
  // ==========================================================

  /// Checks [source] and returns what it holds. Throws [RestoreFailure].
  Future<RestorePreview> inspect(File source) => _inspect(source, 'restore');

  /// [folder] is where the checked copy goes, inside the staging directory.
  Future<RestorePreview> _inspect(File source, String folder) async {
    final int length;
    final List<int> header;
    try {
      length = await source.length();
      header = await _readHeader(source);
    } catch (e) {
      throw RestoreFailure(RestoreFailureReason.unreadable, e);
    }

    final isSqlite = _isSqlite(header);
    // The app's own copies may be bigger (so a restore can be undone);
    // anything else, a file the user picked, has the smaller limit.
    final limit = isSqlite && await isAppCopy(source)
        ? _maxAppCopyBytes
        : _maxPickedBytes;
    if (length > limit) {
      throw RestoreFailure(RestoreFailureReason.tooLarge, '$length > $limit');
    }
    final isJson = !isSqlite && _looksLikeJson(header);
    if (isJson && length > JsonImportLimits.maxBytes) {
      throw const RestoreFailure(RestoreFailureReason.tooLarge);
    }

    final staging = await _freshStagingFile(folder);

    try {
      if (isSqlite) {
        return await _inspectDatabase(source, staging);
      }
      if (isJson) {
        return await _inspectJson(source, staging);
      }
      throw const RestoreFailure(RestoreFailureReason.notABackup);
    } catch (e) {
      await _deleteQuietly(staging);
      if (e is RestoreFailure) rethrow;
      throw RestoreFailure(RestoreFailureReason.damaged, e);
    }
  }

  /// Which files of [export] this app could bring back, so nobody relies on
  /// a backup it would refuse. The .db is checked as a restore does. The
  /// JSON has the same data, and reading it takes many times its size in
  /// memory: only its size is checked, unless it is the only one left.
  Future<RestorableFiles> restorableFiles(DataExport export) async {
    Future<bool> passes(File file) async {
      try {
        // Not the folder of [inspect]: a restore may be waiting for the
        // user's answer with its own copy there.
        await discard(await _inspect(file, 'export-check'));
        return true;
      } on RestoreFailure catch (e) {
        debugPrint('This export cannot be restored: $e');
        return false;
      }
    }

    final database = await passes(export.databaseFile);
    final json =
        await export.jsonFile.length() <= JsonImportLimits.maxBytes &&
        (database || await passes(export.jsonFile));
    return (database: database, json: json);
  }

  Future<RestorePreview> _inspectDatabase(File source, File staging) async {
    final sourceVersion = await _checkSourceDatabase(source, staging);

    await _upgradeAndCheck(staging);

    return RestorePreview(
      stagingFile: staging,
      counts: await _countFile(staging),
      currentCounts: await currentCounts(),
      createdAt:
          _dateFromFileName(p.basename(source.path)) ??
          await _newestChange(staging),
      sourceSchemaVersion: sourceVersion,
      fromJson: false,
    );
  }

  /// The app's own indexes (Drift's), by name, with their CREATE
  /// statement: an index on an expression or a partial one (WHERE) is
  /// allowed in a backup only when it is exactly one of these.
  Map<String, String> get appIndexSql => {
    for (final index in _database.allSchemaEntities.whereType<Index>())
      index.entityName:
          index.createStatementsByDialect[SqlDialect.sqlite] ??
          index.createStatementsByDialect.values.first,
  };

  /// Whether [file] is one of the app's own safety or weekly copies: its
  /// real path (links resolved) is a regular file named like one, right
  /// inside the real [safetyDirectory]. A link, or a file anywhere else
  /// (even one with the same name), is not. Only the size limit depends on
  /// this; every other check runs on every file.
  Future<bool> isAppCopy(File file) async {
    try {
      final name = p.basename(file.path);
      if (!(name.startsWith(safetyPrefix) || name.startsWith(weeklyPrefix)) ||
          !name.endsWith('.db')) {
        return false;
      }
      if (await FileSystemEntity.isLink(file.path)) return false;
      final dir = await _safetyDirectory();
      if (!await dir.exists()) return false;
      final realDir = await dir.resolveSymbolicLinks();
      final real = await file.resolveSymbolicLinks();
      return p.equals(p.dirname(real), realDir) &&
          p.basename(real) == name &&
          await FileSystemEntity.type(real, followLinks: false) ==
              FileSystemEntityType.file;
    } catch (e) {
      debugPrint('Could not tell where $file is from: $e');
      return false;
    }
  }

  /// Checks [source] in a background isolate (a big file would freeze the
  /// screen otherwise) and writes a self-contained copy to [staging].
  /// Returns its schema version. Throws [RestoreFailure], with the same
  /// reasons as before; anything else becomes `damaged` in [inspect].
  Future<int> _checkSourceDatabase(File source, File staging) {
    // Only sendable values go into the isolate: strings, sets, maps, ints.
    final check = SourceDatabaseCheck(
      allowedTableNames: allowedTableNames,
      appIndexSql: appIndexSql,
      schemaVersion: _database.schemaVersion,
    );
    return SourceDatabaseCheck.runInIsolate(check, source.path, staging.path);
  }

  Future<RestorePreview> _inspectJson(File source, File staging) async {
    final Map<String, Object?> data;
    try {
      final decoded = jsonDecode(await source.readAsString());
      if (decoded is! Map<String, Object?>) {
        throw const RestoreFailure(RestoreFailureReason.notABackup);
      }
      data = decoded;
    } on RestoreFailure {
      rethrow;
    } on FormatException catch (e) {
      throw RestoreFailure(RestoreFailureReason.damaged, e);
    }

    if (data['format'] != DataExportService.format) {
      throw const RestoreFailure(RestoreFailureReason.notABackup);
    }

    // Before any row is read. The list names come from
    // [JsonImportLimits.maxRows]; each must still have a limit in
    // [_jsonRowLimits] (a test may pass a map without one).
    for (final key in JsonImportLimits.maxRows.keys) {
      _checkRowLimit(key, data[key]);
    }

    final version = data['schemaVersion'];
    if (version is! int || version < 1) {
      throw const RestoreFailure(RestoreFailureReason.damaged);
    }
    if (version > _database.schemaVersion) {
      throw const RestoreFailure(RestoreFailureReason.newerVersion);
    }
    _checkListsComplete(data, version);

    await _writeJsonToFile(data, version, staging);
    await _upgradeAndCheck(staging);

    final exportedAt = data['exportedAt'];

    return RestorePreview(
      stagingFile: staging,
      counts: await _countFile(staging),
      currentCounts: await currentCounts(),
      createdAt: exportedAt is String
          ? DateTime.tryParse(exportedAt)?.toLocal()
          : null,
      sourceSchemaVersion: version,
      fromJson: true,
    );
  }

  /// Refuses an export that is not whole: every list its [schemaVersion]
  /// had ([JsonExportLists.firstSchema]) must be there and be exactly as
  /// long as `counts` says. Otherwise results would be lost without a word.
  /// A list from a later schema may be missing, but not half there.
  void _checkListsComplete(Map<String, Object?> data, int schemaVersion) {
    final counts = data['counts'];
    if (counts is! Map<String, Object?>) {
      throw const RestoreFailure(RestoreFailureReason.damaged, 'no counts');
    }
    for (final MapEntry(:key, value: firstSchema)
        in JsonExportLists.firstSchema.entries) {
      if (schemaVersion < firstSchema &&
          !data.containsKey(key) &&
          !counts.containsKey(key)) {
        continue;
      }
      final list = data[key];
      final expected = counts[key];
      final actual = switch (list) {
        final List items when key == 'matchActions' => MatchActionsJson.count(
          items,
        ),
        final List items => items.length,
        _ => null,
      };
      if (actual == null || expected != actual) {
        throw RestoreFailure(
          RestoreFailureReason.damaged,
          '$key: $actual, expected $expected',
        );
      }
    }
  }

  /// Refuses [value] (the list under [key]) when it is longer than its
  /// limit. A list without a limit is refused too: every list read from a
  /// JSON export must have one (a check that also runs in release builds,
  /// where an assert would not).
  void _checkRowLimit(String key, Object? value) {
    final limit = _jsonRowLimits[key];
    if (limit == null) {
      throw StateError('no JsonImportLimits.maxRows entry for "$key"');
    }
    if (value is List && value.length > limit) {
      throw RestoreFailure(
        RestoreFailureReason.tooManyRows,
        '$key: ${value.length} > $limit',
      );
    }
  }

  /// Builds a new database at this app's schema from the JSON lists.
  /// Fields added after the export's [schemaVersion] get the value they had
  /// then ([JsonExportFields]); any other missing field is refused.
  Future<void> _writeJsonToFile(
    Map<String, Object?> data,
    int schemaVersion,
    File file,
  ) async {
    final db = _openCopy(file);
    try {
      final rows = <(TableInfo, List<Insertable>)>[];

      List<Map<String, dynamic>> list(String key) {
        final value = data[key];
        _checkRowLimit(key, value);
        if (value == null) return const [];
        if (value is! List) {
          throw RestoreFailure(
            RestoreFailureReason.damaged,
            'not a list: $key',
          );
        }
        return [
          for (final item in value)
            if (item is Map<String, dynamic>)
              item
            else
              throw RestoreFailure(RestoreFailureReason.damaged, key),
        ];
      }

      // Dates in the export are ISO-8601 strings, which the default
      // serializer reads.
      const serializer = ValueSerializer.defaults();

      void read<D extends DataClass>(
        String key,
        TableInfo<Table, D> table,
        D Function(Map<String, dynamic> json, {ValueSerializer? serializer})
        fromJson,
      ) {
        final before = {
          for (final MapEntry(key: field, :value)
              in (JsonExportFields.added[key] ?? const {}).entries)
            if (schemaVersion < value.since) field: value.before,
        };
        final items = <D>[];
        Iterable<String>? fields;
        for (final json in list(key)) {
          final whole = {...before, ...json};
          final item = fromJson(whole, serializer: serializer);
          // Reading a missing field gives null, as if it were empty.
          fields ??= item.toJson().keys;
          for (final field in fields) {
            if (!whole.containsKey(field)) {
              throw RestoreFailure(
                RestoreFailureReason.damaged,
                '$key: no $field',
              );
            }
          }
          items.add(item);
        }
        rows.add((table, items.cast<Insertable>()));
      }

      read('players', db.players, Player.fromJson);
      read('tournaments', db.tournaments, Tournament.fromJson);
      // Exports before schema 14 have no teams.
      read('tournamentTeams', db.tournamentTeams, TournamentTeamData.fromJson);
      read(
        'tournamentPlayers',
        db.tournamentPlayers,
        TournamentPlayer.fromJson,
      );
      read('matches', db.matches, MatchData.fromJson);
      read('matchPlayers', db.matchPlayers, MatchPlayer.fromJson);
      // Exports before schema 9 have no per-player match stats.
      read(
        'matchPlayerStats',
        db.matchPlayerStats,
        MatchPlayerStatsData.fromJson,
      );
      // Exports before schema 14 have no recorded matches.
      rows.add((
        db.matchActions,
        [
          for (final json in list('matchActions'))
            ...MatchActionsJson.decode(json),
        ],
      ));

      await db.transaction(() async {
        await db.batch((batch) {
          for (final (table, items) in rows) {
            batch.insertAll(table, items);
          }
        });
      });
    } on RestoreFailure {
      rethrow;
    } on SqliteException catch (e) {
      // Duplicate ids, missing parents (foreign keys are on)...
      throw RestoreFailure(RestoreFailureReason.damaged, e);
    } on TypeError catch (e) {
      // A missing or wrongly typed field.
      throw RestoreFailure(RestoreFailureReason.damaged, e);
    } finally {
      await db.close();
    }
  }

  /// Runs the normal migrations on [file] (an older backup becomes this
  /// schema), then checks integrity, foreign keys, the columns of every
  /// table and the type of every value ([_checkColumnsAndTypes]).
  Future<void> _upgradeAndCheck(File file) async {
    final db = _openCopy(file);
    try {
      // The first query opens the database and runs the migrations.
      final check = await db.customSelect('PRAGMA integrity_check').get();
      final result = check.isEmpty ? null : check.first.data.values.first;
      if (result != 'ok') {
        throw RestoreFailure(RestoreFailureReason.damaged, result);
      }
      // One is enough: a hostile file can have millions.
      final broken = await db
          .customSelect('SELECT 1 FROM pragma_foreign_key_check LIMIT 1')
          .get();
      if (broken.isNotEmpty) {
        throw const RestoreFailure(
          RestoreFailureReason.damaged,
          'foreign keys',
        );
      }
      await _checkColumnsAndTypes(db);
    } on RestoreFailure {
      rethrow;
    } catch (e) {
      throw RestoreFailure(RestoreFailureReason.damaged, e);
    } finally {
      await db.close();
    }
  }

  /// The columns of [table] in [db], by name: (declared type, not null,
  /// primary key position, hidden). Default values are left out: an
  /// upgraded table can spell them differently from a fresh one.
  static Future<Map<String, (String, int, int, int)>> _columnsOf(
    AppDatabase db,
    String table,
  ) async {
    final rows = await db
        .customSelect(
          'SELECT name, type, "notnull", pk, hidden '
          'FROM pragma_table_xinfo(?)',
          variables: [Variable.withString(table)],
        )
        .get();
    return {
      for (final row in rows)
        (row.read<String>('name')).toLowerCase(): (
          row.read<String>('type').toUpperCase(),
          row.read<int>('notnull'),
          row.read<int>('pk'),
          row.read<int>('hidden'),
        ),
    };
  }

  /// The storage classes (typeof) a value may have in a column declared
  /// as [declaredType], by SQLite's affinity rules. Drift stores booleans
  /// and dates as INTEGER here (no store_date_time_values_as_text in a
  /// build.yaml), text and JSON as TEXT, doubles as REAL.
  static List<String> _allowedStorage(String declaredType) {
    final type = declaredType.toUpperCase();
    if (type.contains('INT')) return const ['integer'];
    if (type.contains('CHAR') ||
        type.contains('CLOB') ||
        type.contains('TEXT')) {
      return const ['text'];
    }
    if (type.isEmpty || type.contains('BLOB')) return const ['blob'];
    if (type.contains('REAL') ||
        type.contains('FLOA') ||
        type.contains('DOUB')) {
      return const ['real', 'integer'];
    }
    // NUMERIC affinity.
    return const ['integer', 'real'];
  }

  /// After the upgrade, every app table in [db] must have exactly the
  /// columns of a fresh install (made by the same code, in memory), and
  /// every value the storage class of its column. A file edited by hand
  /// (an extra column, text in a number column) is refused here, before
  /// anything is restored.
  Future<void> _checkColumnsAndTypes(AppDatabase db) async {
    final fresh = AppDatabase.forTesting(NativeDatabase.memory());
    try {
      for (final table in _tablesOf(fresh)) {
        final name = table.actualTableName;
        final expected = await _columnsOf(fresh, name);
        final actual = await _columnsOf(db, name);
        if (actual.isEmpty) {
          throw RestoreFailure(
            RestoreFailureReason.incompatibleData,
            'missing table $name',
          );
        }
        for (final column in {...expected.keys, ...actual.keys}) {
          if (expected[column] != actual[column]) {
            throw RestoreFailure(
              RestoreFailureReason.incompatibleData,
              '$name.$column: ${actual[column]}, expected ${expected[column]}',
            );
          }
        }

        final wrongType = [
          for (final MapEntry(key: column, value: shape) in expected.entries)
            '("$column" IS NOT NULL AND typeof("$column") NOT IN '
                '(${_allowedStorage(shape.$1).map((t) => "'$t'").join(', ')}))',
        ].join(' OR ');
        final count = await db
            .customSelect('SELECT count(*) AS n FROM "$name" WHERE $wrongType')
            .getSingle();
        final n = count.read<int>('n');
        if (n > 0) {
          throw RestoreFailure(
            RestoreFailureReason.incompatibleData,
            '$name: $n rows with a value of the wrong type',
          );
        }
      }
    } finally {
      await fresh.close();
    }
  }

  Future<BackupCounts> _countFile(File file) async {
    final db = _openCopy(file);
    try {
      return await _count(db);
    } finally {
      await db.close();
    }
  }

  /// What the app holds now.
  Future<BackupCounts> currentCounts() => _count(_database);

  Future<BackupCounts> _count(AppDatabase db) async {
    final row = await db.customSelect('''
      SELECT
        (SELECT COUNT(*) FROM players) AS players,
        (SELECT COUNT(*) FROM tournaments) AS tournaments,
        (SELECT COUNT(*) FROM matches) AS matches,
        (SELECT COUNT(*) FROM matches WHERE status = '${MatchStatus.finished.dbValue}') AS finished
    ''').getSingle();
    return BackupCounts(
      players: row.read<int>('players'),
      tournaments: row.read<int>('tournaments'),
      matches: row.read<int>('matches'),
      finishedMatches: row.read<int>('finished'),
    );
  }

  Future<DateTime?> _newestChange(File file) async {
    final db = _openCopy(file);
    try {
      final rows = await (db.selectOnly(
        db.matches,
      )..addColumns([db.matches.updatedAt.max()])).get();
      final tournaments = await (db.selectOnly(
        db.tournaments,
      )..addColumns([db.tournaments.updatedAt.max()])).get();
      final players = await (db.selectOnly(
        db.players,
      )..addColumns([db.players.updatedAt.max()])).get();
      final dates = [
        rows.first.read(db.matches.updatedAt.max()),
        tournaments.first.read(db.tournaments.updatedAt.max()),
        players.first.read(db.players.updatedAt.max()),
      ].whereType<DateTime>();
      if (dates.isEmpty) return null;
      return dates.reduce((a, b) => a.isAfter(b) ? a : b);
    } finally {
      await db.close();
    }
  }

  /// "ludorank-20261127-103005.db" (an export) -> that UTC time, local.
  static DateTime? _dateFromFileName(String name) {
    final match = RegExp(
      r'ludorank-(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})(\d{2})',
    ).firstMatch(name);
    if (match == null) return null;
    final parts = [for (var i = 1; i <= 6; i++) int.parse(match.group(i)!)];
    return DateTime.utc(
      parts[0],
      parts[1],
      parts[2],
      parts[3],
      parts[4],
      parts[5],
    ).toLocal();
  }

  // ==========================================================
  // APPLY
  // ==========================================================

  /// Replaces all data with [preview]'s. Returns the safety copy of the
  /// data that was there before. Throws [RestoreFailure]; then nothing
  /// changed (and the older safety copies are all still there).
  /// [RestoreFailureReason.currentTooLarge] when that copy would be bigger
  /// than [maxAppCopyBytes]: it could never be restored, so the restore
  /// does not start.
  Future<File> apply(RestorePreview preview) async {
    final staging = preview.stagingFile;
    if (!await staging.exists()) {
      throw const RestoreFailure(RestoreFailureReason.applyFailed);
    }

    await _waitForPendingSaves();

    // 1. Keep the current data first. The older copies stay until the
    // restore worked: one that fails must not cost an undo.
    final File safety;
    try {
      safety = await _writeCopy(safetyPrefix);
    } on RestoreFailure {
      rethrow;
    } catch (e) {
      throw RestoreFailure(RestoreFailureReason.applyFailed, e);
    }

    // 2. Replace every table in one transaction.
    const alias = 'restore_src';
    final db = _database;
    var attached = false;
    try {
      await db.customStatement('ATTACH DATABASE ? AS $alias', [staging.path]);
      attached = true;

      final tables = _tablesOf(db);
      await db.transaction(() async {
        for (final table in tables.reversed) {
          await db.customStatement('DELETE FROM "${table.actualTableName}"');
        }
        for (final table in tables) {
          final columns = table.$columns.map((c) => '"${c.name}"').join(', ');
          await db.customStatement(
            'INSERT INTO main."${table.actualTableName}" ($columns) '
            'SELECT $columns FROM $alias."${table.actualTableName}"',
          );
        }
        final broken = await db
            .customSelect('PRAGMA main.foreign_key_check')
            .get();
        if (broken.isNotEmpty) {
          throw StateError('foreign keys broken after restore');
        }
      });
    } catch (e) {
      // Nothing changed, so there is nothing to undo with it.
      await _deleteQuietly(safety);
      throw RestoreFailure(RestoreFailureReason.applyFailed, e);
    } finally {
      if (attached) {
        try {
          await db.customStatement('DETACH DATABASE $alias');
        } catch (e) {
          debugPrint('Detach after restore failed: $e');
        }
      }
    }

    db.notifyUpdates({
      for (final table in _tablesOf(db)) TableUpdate.onTable(table),
    });

    await _deleteOldCopies(safetyPrefix, keep: keepSafetyBackups);
    await _deleteQuietly(staging);
    await _checkpointQuietly();

    return safety;
  }

  /// Writes the current data to a new file in the safety folder. Throws
  /// [RestoreFailure] (currentTooLarge) when the copy is too big to be
  /// restored. The caller deletes the older copies ([_deleteOldCopies]).
  Future<File> _writeCopy(String prefix) async {
    await _database.checkpointWal();
    final dir = await _safetyDirectory();
    await dir.create(recursive: true);

    final stamp = _now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[^0-9]'),
      '',
    );
    // The order of the copies comes from a number that only goes up, not
    // from the time: after the device clock is set back, a new copy must
    // still be the newest, or the rotation below could delete it (and the
    // undo button would offer an older one).
    final existing = await _copies(prefix);
    final next = existing.isEmpty ? 1 : _sequenceOf(existing.first, prefix) + 1;
    final file = File(
      p.join(dir.path, '$prefix$_sequenceMark${_padSequence(next)}-$stamp.db'),
    );

    // Written under another name first (not listed by [_copies]), and
    // only kept once it is known to be restorable: a copy over [maxAppCopyBytes] would be refused by
    // [inspect], so it must not push a good one out.
    final pending = File('${file.path}.part');
    await _deleteQuietly(pending);
    try {
      await _database.customStatement('VACUUM INTO ?', [pending.path]);
      final size = await pending.length();
      if (size > _maxAppCopyBytes) {
        throw RestoreFailure(
          RestoreFailureReason.currentTooLarge,
          '$prefix copy: $size > $_maxAppCopyBytes',
        );
      }
    } catch (_) {
      await _deleteQuietly(pending);
      rethrow;
    }
    if (await file.exists()) await file.delete();
    return pending.rename(file.path);
  }

  /// Keeps only the newest [keep] copies. Never throws: the new copy, or
  /// the restore, already worked, and the next one deletes what is left.
  Future<void> _deleteOldCopies(String prefix, {required int keep}) async {
    try {
      for (final extra in (await _copies(prefix)).skip(keep)) {
        await _deleteQuietly(extra);
      }
    } catch (e) {
      debugPrint('Old copies were not deleted: $e');
    }
  }

  /// The copies made before earlier restores, newest first.
  Future<List<File>> safetyBackups() => _copies(safetyPrefix);

  /// The automatic weekly copies, newest first.
  Future<List<File>> weeklyBackups() => _copies(weeklyPrefix);

  Future<List<File>> _copies(String prefix) async {
    final dir = await _safetyDirectory();
    if (!await dir.exists()) return const [];
    final files = await dir
        .list()
        .where(
          (entity) =>
              entity is File &&
              p.basename(entity.path).startsWith(prefix) &&
              entity.path.endsWith('.db'),
        )
        .cast<File>()
        .toList();
    files.sort((a, b) {
      final bySequence = _sequenceOf(
        b,
        prefix,
      ).compareTo(_sequenceOf(a, prefix));
      if (bySequence != 0) return bySequence;
      return p.basename(b.path).compareTo(p.basename(a.path));
    });
    return files;
  }

  /// Marks a copy name that carries its sequence number
  /// (`before-restore-s000000004-20261212170000.db`). Older names
  /// (`before-restore-20261212170000.db`) have none.
  static const String _sequenceMark = 's';

  static const int _sequenceDigits = 9;

  static String _padSequence(int n) =>
      n.toString().padLeft(_sequenceDigits, '0');

  /// The copy's sequence number; 0 for an older name without one, so the
  /// numbered copies always come first (older ones keep their name order
  /// among themselves).
  static int _sequenceOf(File file, String prefix) {
    final rest = p.basenameWithoutExtension(file.path).substring(prefix.length);
    final match = RegExp(r'^s(\d+)-').firstMatch(rest);
    return match == null ? 0 : int.parse(match.group(1)!);
  }

  /// Saves a weekly copy on the device when the newest one is a week old
  /// (or there is none) and there is data to keep. The newest
  /// [keepWeeklyBackups] are kept. Returns the new file, or null when
  /// none was due. Throws [RestoreFailure] (currentTooLarge), keeping the
  /// older copies, when the data is too big for a restorable copy.
  Future<File?> weeklyBackupIfDue() async {
    final newest = (await weeklyBackups()).firstOrNull;
    final at = newest == null ? null : safetyBackupDate(newest);
    // A copy dated in the future (the clock was set back since) does not
    // hold the next one back.
    final now = _now();
    if (at != null && !at.isAfter(now) && now.difference(at) < weeklyEvery) {
      return null;
    }
    if ((await currentCounts()).isEmpty) return null;
    await _waitForPendingSaves();
    final saved = await _writeCopy(weeklyPrefix);
    await _deleteOldCopies(weeklyPrefix, keep: keepWeeklyBackups);
    return saved;
  }

  /// When a safety or weekly copy was written (from its name), local
  /// time.
  static DateTime? safetyBackupDate(File file) {
    final digits = p
        .basenameWithoutExtension(file.path)
        .replaceFirst(safetyPrefix, '')
        .replaceFirst(weeklyPrefix, '')
        .replaceFirst(RegExp(r'^s\d+-'), '');
    if (digits.length < 14) return null;
    return DateTime.tryParse(
      '${digits.substring(0, 8)}T${digits.substring(8, 14)}Z',
    )?.toLocal();
  }

  /// Deletes a checked copy the user decided not to restore.
  Future<void> discard(RestorePreview preview) =>
      _deleteQuietly(preview.stagingFile);

  // ==========================================================
  // FILES
  // ==========================================================

  Future<File> _freshStagingFile(String folder) async {
    final dir = Directory(p.join((await _stagingDirectory()).path, folder));
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    return File(p.join(dir.path, 'staging.db'));
  }

  static Future<List<int>> _readHeader(File file) async {
    final handle = await file.open();
    try {
      return await handle.read(64);
    } finally {
      await handle.close();
    }
  }

  static const _sqliteMagic = 'SQLite format 3\u0000';

  static bool _isSqlite(List<int> header) {
    if (header.length < _sqliteMagic.length) return false;
    for (var i = 0; i < _sqliteMagic.length; i++) {
      if (header[i] != _sqliteMagic.codeUnitAt(i)) return false;
    }
    return true;
  }

  static bool _looksLikeJson(List<int> header) {
    for (final byte in header) {
      // Skip a UTF-8 byte order mark and white space.
      if (byte == 0xEF || byte == 0xBB || byte == 0xBF) continue;
      if (byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D) {
        continue;
      }
      return byte == 0x7B; // {
    }
    return false;
  }

  Future<void> _deleteQuietly(File file) async {
    for (final path in [file.path, '${file.path}-wal', '${file.path}-shm']) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (e) {
        debugPrint('Could not delete $path: $e');
      }
    }
  }

  Future<void> _checkpointQuietly() async {
    try {
      await _database.checkpointWal();
    } catch (e) {
      debugPrint('Checkpoint after restore failed: $e');
    }
  }
}
