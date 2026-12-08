import 'dart:convert';
import 'dart:io';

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

  /// Bigger than [BackupRestoreService.maxFileBytes].
  tooLarge,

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
/// 2. [apply] first saves the current data to [safetyDirectory]
///    (the newest [keepSafetyBackups] are kept), then replaces every table
///    in ONE transaction: either all of the backup is in, or nothing
///    changed.
class BackupRestoreService {
  static const int maxFileBytes = 200 * 1024 * 1024;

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

  BackupRestoreService({
    required AppDatabase database,
    required Future<void> Function() waitForPendingSaves,
    required Future<Directory> Function() stagingDirectory,
    required Future<Directory> Function() safetyDirectory,
    DateTime Function()? now,
  }) : _database = database,
       _waitForPendingSaves = waitForPendingSaves,
       _stagingDirectory = stagingDirectory,
       _safetyDirectory = safetyDirectory,
       _now = now ?? DateTime.now;

  /// Tables in parent-first order (insert order; delete runs backwards).
  List<TableInfo> _tablesOf(AppDatabase db) => [
    db.players,
    db.tournaments,
    db.tournamentPlayers,
    db.matches,
    db.matchPlayers,
    db.matchPlayerStats,
  ];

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

    if (length > maxFileBytes) {
      throw const RestoreFailure(RestoreFailureReason.tooLarge);
    }

    final staging = await _freshStagingFile();

    try {
      if (_isSqlite(header)) {
        return await _inspectDatabase(source, staging);
      }
      if (_looksLikeJson(header)) {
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
    final sourceVersion = _checkSourceDatabase(source, staging);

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

  /// Opens [source] read-only, checks it is a LudoRank database this app
  /// can read, and writes a self-contained copy to [staging].
  /// Returns its schema version.
  int _checkSourceDatabase(File source, File staging) {
    final sqlite.Database raw;
    try {
      raw = sqlite.sqlite3.open(source.path, mode: sqlite.OpenMode.readOnly);
    } catch (e) {
      throw RestoreFailure(RestoreFailureReason.unreadable, e);
    }

    try {
      final version = raw.select('PRAGMA user_version').first.values.first;
      if (version is! int || version < 1) {
        throw const RestoreFailure(RestoreFailureReason.notABackup);
      }

      final tables = {
        for (final row in raw.select(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          row['name'] as String,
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

      if (version > _database.schemaVersion) {
        throw const RestoreFailure(RestoreFailureReason.newerVersion);
      }

      _checkIntegrity(raw);

      // A compact copy of one consistent snapshot of the file.
      raw.execute('VACUUM INTO ?', [staging.path]);

      return version;
    } on RestoreFailure {
      rethrow;
    } on sqlite.SqliteException catch (e) {
      throw RestoreFailure(RestoreFailureReason.damaged, e);
    } finally {
      raw.close();
    }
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

  /// Builds a new database at this app's schema from the JSON lists.
  /// Columns added after the export's schema get their defaults.
  Future<void> _writeJsonToFile(Map<String, Object?> data, File file) async {
    final db = AppDatabase.forTesting(NativeDatabase(file));
    try {
      final rows = <(TableInfo, List<Insertable>)>[];

      List<Map<String, dynamic>> list(String key) {
        final value = data[key];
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
  /// schema), then checks integrity and foreign keys.
  Future<void> _upgradeAndCheck(File file) async {
    final db = AppDatabase.forTesting(NativeDatabase(file));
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
    } on RestoreFailure {
      rethrow;
    } catch (e) {
      throw RestoreFailure(RestoreFailureReason.damaged, e);
    } finally {
      await db.close();
    }
  }

  void _checkIntegrity(sqlite.Database raw) {
    final rows = raw.select('PRAGMA integrity_check');
    final result = rows.isEmpty ? null : rows.first.values.first;
    if (result != 'ok') {
      throw RestoreFailure(RestoreFailureReason.damaged, result);
    }
  }

  Future<BackupCounts> _countFile(File file) async {
    final db = AppDatabase.forTesting(NativeDatabase(file));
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
    final db = AppDatabase.forTesting(NativeDatabase(file));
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
  /// changed.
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
  /// keeps only the newest [keepSafetyBackups] of them.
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
    final file = File(p.join(dir.path, '$prefix$stamp.db'));
    if (await file.exists()) await file.delete();
    await _database.customStatement('VACUUM INTO ?', [file.path]);

    final old = await _copies(prefix);
    for (final extra in old.skip(keep)) {
      await _deleteQuietly(extra);
    }

    return file;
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
    files.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    return files;
  }

  /// Saves a weekly copy on the device when the newest one is a week old
  /// (or there is none) and there is data to keep. The newest
  /// [keepWeeklyBackups] are kept. Returns the new file, or null when
  /// none was due.
  Future<File?> weeklyBackupIfDue() async {
    final newest = (await weeklyBackups()).firstOrNull;
    final at = newest == null ? null : safetyBackupDate(newest);
    if (at != null && _now().difference(at) < weeklyEvery) return null;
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
        .replaceFirst(weeklyPrefix, '');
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
