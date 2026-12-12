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
import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';

/// Why a backup file cannot be restored. Each reason has its own Arabic
/// message (see [RestoreFailure.message]).
enum RestoreFailureReason {
  /// Not a SQLite database and not a LudoRank JSON export.
  notABackup,

  /// Bigger than [BackupRestoreService.maxFileBytes] (a .db the user
  /// picked), [BackupRestoreService.maxAppCopyBytes] (a copy the app made
  /// itself) or [JsonImportLimits.maxBytes] (a JSON export).
  tooLarge,

  /// The copy of the current data that [BackupRestoreService.apply] saves
  /// first would be bigger than [BackupRestoreService.maxAppCopyBytes], so
  /// it could never be restored. Nothing was changed.
  currentTooLarge,

  /// A JSON export with more rows in one list than [JsonImportLimits]
  /// allows.
  tooManyRows,

  /// A .db with things LudoRank never makes: triggers, views, virtual
  /// tables or tables that are not the app's.
  unexpectedContent,

  /// After the upgrade, a table's columns are not the ones this app makes
  /// (missing, extra or of another type), or a value has the wrong type
  /// (text in a number column, say).
  incompatibleData,

  /// Made by a newer app version (its schema is newer than this one).
  newerVersion,

  /// A database or JSON file that is damaged or missing data.
  damaged,

  /// The file could not be read at all.
  unreadable,

  /// Writing the new data failed; nothing was changed.
  applyFailed,
}

class RestoreFailure implements Exception {
  final RestoreFailureReason reason;

  /// Technical detail for the log, never shown to the user.
  final Object? cause;

  const RestoreFailure(this.reason, [this.cause]);

  String get message => switch (reason) {
    RestoreFailureReason.notABackup =>
      'الملف ده مش نسخة احتياطية من LudoRank. اختار ملف .db أو .json '
          'اتعمل من "اعمل نسخة".',
    RestoreFailureReason.tooLarge =>
      'الملف كبير جدًا على إنه نسخة من LudoRank.',
    RestoreFailureReason.currentTooLarge =>
      'بياناتك الحالية كبيرة جدًا، ومش هنقدر نحفظ منها نسخة أمان ينفع '
          'ترجّعها بعدين، فوقّفنا الاسترجاع. بياناتك الحالية زي ما هي.',
    RestoreFailureReason.tooManyRows =>
      'الملف فيه بيانات أكتر بكتير من أي نسخة عادية من LudoRank، '
          'ومينفعش نسترجعه. بياناتك الحالية زي ما هي.',
    RestoreFailureReason.unexpectedContent =>
      'الملف ده فيه حاجات التطبيق مبيعملهاش (جداول أو أوامر زيادة)، '
          'فمش هنسترجعه عشان الأمان. بياناتك الحالية زي ما هي.',
    RestoreFailureReason.incompatibleData =>
      'جداول الملف ده أو بياناته مش بالشكل اللي التطبيق بيعمله، فممكن '
          'يكون بايظ أو حد عدّل فيه. مش هنسترجعه، وبياناتك الحالية زي ما هي.',
    RestoreFailureReason.newerVersion =>
      'النسخة دي اتعملت من إصدار أحدث من التطبيق. حدّث التطبيق الأول '
          'وبعدين استرجعها.',
    RestoreFailureReason.damaged =>
      'الملف ده بايظ أو ناقص، ومينفعش نسترجعه. بياناتك الحالية زي ما هي.',
    RestoreFailureReason.unreadable => 'مقدرناش نقرا الملف. جرّب تختاره تاني.',
    RestoreFailureReason.applyFailed =>
      'حصلت مشكلة وإحنا بنسترجع النسخة، ومتغيرش أي حاجة في بياناتك.',
  };

  @override
  String toString() => 'RestoreFailure($reason, $cause)';
}

/// How many rows a set of data has (a backup or the current data).
class BackupCounts {
  final int players;
  final int tournaments;
  final int matches;
  final int finishedMatches;

  const BackupCounts({
    required this.players,
    required this.tournaments,
    required this.matches,
    required this.finishedMatches,
  });

  bool get isEmpty => players == 0 && tournaments == 0 && matches == 0;
}

/// A checked backup, ready to replace the current data.
class RestorePreview {
  /// The checked copy, at this app's schema, inside the app's own folder.
  final File stagingFile;

  /// What the backup holds.
  final BackupCounts counts;

  /// What the app holds now (shown next to [counts]).
  final BackupCounts currentCounts;

  /// When the backup was made: the JSON's exportedAt, the date in the
  /// export file name, or else the newest change inside it.
  final DateTime? createdAt;

  /// The schema the file was made with (older ones were upgraded).
  final int sourceSchemaVersion;

  final bool fromJson;

  const RestorePreview({
    required this.stagingFile,
    required this.counts,
    required this.currentCounts,
    required this.createdAt,
    required this.sourceSchemaVersion,
    required this.fromJson,
  });
}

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
  /// has its own, smaller limit ([JsonImportLimits.maxBytes]).
  static const int maxFileBytes = 50 * 1024 * 1024;

  /// The biggest .db accepted when it is a copy the app made itself (a
  /// safety copy before a restore, or a weekly copy) in its own private
  /// folder ([isAppCopy]). Bigger than [maxFileBytes], so a user whose data
  /// grew past 50 MB can still undo a restore; every other check still
  /// runs on it. [apply] refuses to start when the safety copy it just
  /// made is bigger than this, so a restore can always be undone.
  static const int maxAppCopyBytes = 1024 * 1024 * 1024;

  /// Tables that older schemas had and the current one does not, so a
  /// backup from those versions is not refused. Empty today: every table
  /// schema 1 to 13 ever had is still in Drift's schema (the test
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
    db.tournamentPlayers,
    db.matches,
    db.matchPlayers,
    db.matchPlayerStats,
  ];

  /// Opens a copy made from a backup (the staging file), with the same
  /// lock-down as the backup itself.
  static AppDatabase _openCopy(File file) =>
      AppDatabase.forTesting(NativeDatabase(file, setup: hardenConnection));

  // ==========================================================
  // INSPECT
  // ==========================================================

  /// Checks [source] and returns what it holds. Throws [RestoreFailure].
  Future<RestorePreview> inspect(File source) async {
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

    final staging = await _freshStagingFile();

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

    await _writeJsonToFile(data, staging);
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
  /// Columns added after the export's schema get their defaults.
  Future<void> _writeJsonToFile(Map<String, Object?> data, File file) async {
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

      rows.add((
        db.players,
        [
          for (final json in list('players'))
            Player.fromJson(json, serializer: serializer),
        ],
      ));
      rows.add((
        db.tournaments,
        [
          for (final json in list('tournaments'))
            Tournament.fromJson(
              _withDefaults(json, TournamentJsonDefaults.values),
              serializer: serializer,
            ),
        ],
      ));
      rows.add((
        db.tournamentPlayers,
        [
          for (final json in list('tournamentPlayers'))
            TournamentPlayer.fromJson(json, serializer: serializer),
        ],
      ));
      rows.add((
        db.matches,
        [
          for (final json in list('matches'))
            MatchData.fromJson(
              _withDefaults(json, MatchJsonDefaults.values),
              serializer: serializer,
            ),
        ],
      ));
      rows.add((
        db.matchPlayers,
        [
          for (final json in list('matchPlayers'))
            MatchPlayer.fromJson(
              _withDefaults(json, MatchPlayerJsonDefaults.values),
              serializer: serializer,
            ),
        ],
      ));
      // Exports before schema 9 have no per-player match stats.
      rows.add((
        db.matchPlayerStats,
        [
          for (final json in list('matchPlayerStats'))
            MatchPlayerStatsData.fromJson(json, serializer: serializer),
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

  static Map<String, dynamic> _withDefaults(
    Map<String, dynamic> json,
    Map<String, Object?> defaults,
  ) {
    return {
      ...defaults,
      for (final entry in json.entries)
        if (entry.value != null || !defaults.containsKey(entry.key))
          entry.key: entry.value,
    };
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
      final broken = await db.customSelect('PRAGMA foreign_key_check').get();
      if (broken.isNotEmpty) {
        throw RestoreFailure(
          RestoreFailureReason.damaged,
          'foreign keys: ${broken.length}',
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

    // 1. Keep the current data first.
    final File safety;
    try {
      safety = await _writeSafetyCopy();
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

    await _deleteQuietly(staging);
    await _checkpointQuietly();

    return safety;
  }

  /// Writes the current data to a new file in the safety folder and
  /// keeps only the newest [keepSafetyBackups] of them. Throws
  /// [RestoreFailure] (currentTooLarge) when the copy is too big to be
  /// restored ([_writeCopy]).
  Future<File> _writeSafetyCopy() =>
      _writeCopy(prefix: safetyPrefix, keep: keepSafetyBackups);

  Future<File> _writeCopy({required String prefix, required int keep}) async {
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
    // only kept, and the older copies rotated, once it is known to be
    // restorable: a copy over [maxAppCopyBytes] would be refused by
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
    final saved = await pending.rename(file.path);

    final old = await _copies(prefix);
    for (final extra in old.skip(keep)) {
      await _deleteQuietly(extra);
    }

    return saved;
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
    return _writeCopy(prefix: weeklyPrefix, keep: keepWeeklyBackups);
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

  Future<File> _freshStagingFile() async {
    final dir = Directory(p.join((await _stagingDirectory()).path, 'restore'));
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

/// The checks on a .db chosen for restore, before anything else touches
/// it: read-only, locked down, run in a background isolate.
///
/// Holds only sendable values (no database, no closures), so it can be
/// handed to [Isolate.run]. [BackupRestoreService] fills it from the live
/// database.
@visibleForTesting
final class SourceDatabaseCheck {
  /// The app's tables a backup may have
  /// ([BackupRestoreService.allowedTableNames]).
  final Set<String> allowedTableNames;

  /// The app's own indexes ([BackupRestoreService.appIndexSql]).
  final Map<String, String> appIndexSql;

  /// The newest schema this app reads.
  final int schemaVersion;

  const SourceDatabaseCheck({
    required this.allowedTableNames,
    required this.appIndexSql,
    required this.schemaVersion,
  });

  /// Runs [run] in a new isolate. A [RestoreFailure] thrown there comes
  /// back as it is.
  static Future<int> runInIsolate(
    SourceDatabaseCheck check,
    String sourcePath,
    String stagingPath,
  ) => Isolate.run(
    () => check.run(sourcePath, stagingPath),
    debugName: 'restore check',
  );

  /// Opens a file from outside for reading only: read-only mode,
  /// [BackupRestoreService.hardenConnection], and `query_only` so not
  /// even a statement on this connection can change it.
  static sqlite.Database openReadOnly(String path) {
    final raw = sqlite.sqlite3.open(path, mode: sqlite.OpenMode.readOnly);
    try {
      BackupRestoreService.hardenConnection(raw);
      raw.execute('PRAGMA query_only = ON');
    } catch (_) {
      raw.close();
      rethrow;
    }
    return raw;
  }

  /// Opens [sourcePath] read-only, checks it is a LudoRank database this
  /// app can read, and writes a self-contained copy to [stagingPath].
  /// Returns its schema version.
  int run(String sourcePath, String stagingPath) {
    final sqlite.Database raw;
    try {
      raw = openReadOnly(sourcePath);
    } catch (e) {
      throw RestoreFailure(RestoreFailureReason.unreadable, e);
    }

    final int version;
    try {
      final stored = raw.select('PRAGMA user_version').first.values.first;
      if (stored is! int || stored < 1) {
        throw const RestoreFailure(RestoreFailureReason.notABackup);
      }
      version = stored;

      _checkSchema(raw);

      if (version > schemaVersion) {
        throw const RestoreFailure(RestoreFailureReason.newerVersion);
      }

      _checkIntegrity(raw);

      // A compact copy of one consistent snapshot of the file. VACUUM INTO
      // writes a NEW file, which query_only refuses, so it is lifted for
      // this one statement; the source stays opened read-only.
      raw.execute('PRAGMA query_only = OFF');
      raw.execute('VACUUM INTO ?', [stagingPath]);
    } on RestoreFailure {
      rethrow;
    } on sqlite.SqliteException catch (e) {
      throw RestoreFailure(RestoreFailureReason.damaged, e.toString());
    } finally {
      raw.close();
    }

    // The checks above and the copy are separate reads: the file could
    // have changed in between. What is restored is the copy, so it is
    // checked again.
    _checkCopy(stagingPath, version);

    return version;
  }

  /// Runs [_checkSchema] on the copy at [stagingPath], which must still
  /// have the schema [version] read from the backup.
  void _checkCopy(String stagingPath, int version) {
    final sqlite.Database raw;
    try {
      raw = openReadOnly(stagingPath);
    } catch (e) {
      throw RestoreFailure(RestoreFailureReason.damaged, e.toString());
    }
    try {
      final copyVersion = raw.select('PRAGMA user_version').first.values.first;
      if (copyVersion != version) {
        throw RestoreFailure(
          RestoreFailureReason.damaged,
          'version changed: $version -> $copyVersion',
        );
      }
      _checkSchema(raw);
    } on RestoreFailure {
      rethrow;
    } on sqlite.SqliteException catch (e) {
      throw RestoreFailure(RestoreFailureReason.damaged, e.toString());
    } finally {
      raw.close();
    }
  }

  /// Checks that [raw] holds the app's tables and nothing LudoRank never
  /// makes (see [_unexpectedSchemaEntry] and [_unexpectedIndex]); throws
  /// [RestoreFailure].
  void _checkSchema(sqlite.Database raw) {
    final entries = <_SchemaRow>[
      for (final row in raw.select(
        'SELECT type, name, tbl_name, rootpage, sql FROM sqlite_master',
      ))
        (
          type: row['type'] as String?,
          name: row['name'] as String?,
          table: row['tbl_name'] as String?,
          rootpage: row['rootpage'] as int?,
          sql: row['sql'] as String?,
        ),
    ];
    final tables = {
      for (final entry in entries)
        if (entry.type == 'table' && entry.name != null) entry.name!,
    };
    const required = {
      'players',
      'tournaments',
      'tournament_players',
      'matches',
      'match_players',
    };
    if (!tables.containsAll(required)) {
      throw const RestoreFailure(RestoreFailureReason.notABackup);
    }

    final unexpected =
        _unexpectedSchemaEntry(entries) ?? _unexpectedIndex(raw, entries);
    if (unexpected != null) {
      throw RestoreFailure(RestoreFailureReason.unexpectedContent, unexpected);
    }

    // SQLite's own view of the tables: a virtual table (or the shadow
    // table of one) whose sqlite_master row was edited to look normal
    // still shows up here.
    for (final row in raw.select(
      "SELECT name, type FROM pragma_table_list WHERE schema = 'main'",
    )) {
      final type = row['type'] as String?;
      if (type != 'table') {
        // 'virtual', 'shadow', 'view', or anything newer.
        throw RestoreFailure(
          RestoreFailureReason.unexpectedContent,
          '$type ${row['name']}',
        );
      }
    }
  }

  /// The first thing in a backup's sqlite_master that LudoRank never
  /// makes, as a short description for the log; null when there is none.
  ///
  /// Allowed: the [allowedTableNames] and
  /// [BackupRestoreService.sqliteInternalTableNames] (stored tables:
  /// rootpage above 0), and indexes on the [allowedTableNames] (including
  /// sqlite_autoindex_*).
  /// Refused: triggers, views, virtual tables (rootpage 0, whatever their
  /// name or SQL text), any other table, any other sqlite_* name, and an
  /// index on any other table.
  String? _unexpectedSchemaEntry(List<_SchemaRow> entries) {
    final allowed = allowedTableNames;

    for (final entry in entries) {
      final name = entry.name;
      switch (entry.type) {
        case 'table':
          // Only a virtual table has no pages of its own.
          if ((entry.rootpage ?? 0) <= 0) return 'virtual table $name';
          if (name == null ||
              !(allowed.contains(name) ||
                  BackupRestoreService.sqliteInternalTableNames.contains(
                    name,
                  ))) {
            return 'table $name';
          }
        case 'index':
          if (!allowed.contains(entry.table)) {
            return 'index $name on ${entry.table}';
          }
          if (name == null ||
              (name.toLowerCase().startsWith('sqlite_') &&
                  !name.startsWith('sqlite_autoindex_${entry.table}_'))) {
            return 'index $name on ${entry.table}';
          }
        default:
          // 'trigger', 'view', or anything else.
          return '${entry.type} $name';
      }
    }
    return null;
  }

  /// An index on an expression (index_xinfo cid -2) or a partial one
  /// (WHERE) runs SQL from the file on every write to its table. The app
  /// makes neither, so one is refused unless its CREATE statement is
  /// exactly one of the app's own ([appIndexSql]). Null when all is well.
  String? _unexpectedIndex(sqlite.Database raw, List<_SchemaRow> entries) {
    for (final entry in entries) {
      if (entry.type != 'index' || entry.name == null) continue;
      final name = entry.name!;
      final expression = raw.select(
        'SELECT 1 FROM pragma_index_xinfo(?) WHERE cid = -2',
        [name],
      ).isNotEmpty;
      final partial = raw.select(
        'SELECT 1 FROM pragma_index_list(?) WHERE name = ? AND partial',
        [entry.table, name],
      ).isNotEmpty;
      if (!expression && !partial) continue;
      final own = appIndexSql[name];
      if (own != null && entry.sql != null && _sameSql(own, entry.sql!)) {
        continue;
      }
      return '${expression ? 'expression' : 'partial'} index $name '
          'on ${entry.table}';
    }
    return null;
  }

  /// Equal apart from spacing, letter case, a trailing semicolon and
  /// IF NOT EXISTS (SQLite does not keep it in sqlite_master).
  static bool _sameSql(String a, String b) {
    String norm(String s) => s
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceFirst(RegExp(r'if not exists ', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*;\s*$'), '')
        .trim()
        .toLowerCase();
    return norm(a) == norm(b);
  }

  static void _checkIntegrity(sqlite.Database raw) {
    final rows = raw.select('PRAGMA integrity_check');
    final result = rows.isEmpty ? null : rows.first.values.first;
    if (result != 'ok') {
      throw RestoreFailure(RestoreFailureReason.damaged, result);
    }
  }
}

/// The limits for a JSON export being restored, all in one place.
///
/// Far above what a club ever plays (a few hundred matches a year), so a
/// real export never comes close; they only stop a file that would fill
/// the phone's memory. The .db path has [BackupRestoreService.maxFileBytes]
/// (and [BackupRestoreService.maxAppCopyBytes] for the app's own copies)
/// instead (SQLite reads it page by page).
///
/// When a new list is added to the export (for example a per-match log of
/// every move, planned for a later schema), add its limit here and
/// revisit [maxBytes]: a log like that is much bigger than the lists
/// today.
abstract final class JsonImportLimits {
  /// The biggest JSON file accepted (the whole file is read into memory,
  /// then decoded into maps several times its size). Revisit with the
  /// per-match action log (schema 14).
  static const int maxBytes = 32 * 1024 * 1024;

  /// The most items in each list of the export, by its key.
  static const Map<String, int> maxRows = {
    'players': 20000,
    'tournaments': 10000,
    'tournamentPlayers': 200000,
    'matches': 200000,
    // Up to 4 players in each match.
    'matchPlayers': 800000,
    'matchPlayerStats': 800000,
  };
}

/// One row of a backup's sqlite_master, as the restore checks read it.
typedef _SchemaRow = ({
  String? type,
  String? name,
  String? table,
  int? rootpage,
  String? sql,
});

/// Values for tournament fields that older exports do not have.
abstract final class TournamentJsonDefaults {
  static const Map<String, Object?> values = {'gameModes': 'fast'};
}

/// Values for match fields that older exports do not have.
abstract final class MatchJsonDefaults {
  static const Map<String, Object?> values = {
    'gameMode': 'fast',
    // Exports before schema 10: every match started with seat 1.
    'startingSeat': 1,
    // Exports before schema 11 had no finals.
    'isFinal': false,
    // Exports before schema 13: every match had the default colours.
    'seatColors': null,
  };
}

/// Values for match player fields that older exports do not have.
abstract final class MatchPlayerJsonDefaults {
  static const Map<String, Object?> values = {
    // Exports before schema 12: nobody had withdrawn.
    'withdrawn': false,
  };
}
