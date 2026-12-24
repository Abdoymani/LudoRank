part of 'backup_restore_service.dart';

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

  /// Runs [_checkSchema] and [_checkText] on the copy at [stagingPath],
  /// which must still have the schema [version] read from the backup.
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
      _checkText(raw);
    } on RestoreFailure {
      rethrow;
    } on sqlite.SqliteException catch (e) {
      throw RestoreFailure(RestoreFailureReason.damaged, e.toString());
    } finally {
      raw.close();
    }
  }

  /// Reads every row once: text that is not UTF-8 passes SQLite's own
  /// checks, but the app could not read its row after the restore, and
  /// every export and every list with that row would fail.
  void _checkText(sqlite.Database raw) {
    for (final table in allowedTableNames) {
      if (raw.select(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
        [table],
      ).isEmpty) {
        continue; // Newer than the backup.
      }
      final statement = raw.prepare('SELECT * FROM "$table"');
      try {
        final rows = statement.selectCursor();
        while (rows.moveNext()) {}
      } on FormatException catch (e) {
        throw RestoreFailure(
          RestoreFailureReason.damaged,
          '$table: unreadable text (${e.message})',
        );
      } finally {
        statement.close();
      }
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

/// One row of a backup's sqlite_master, as the restore checks read it.
typedef _SchemaRow = ({
  String? type,
  String? name,
  String? table,
  int? rootpage,
  String? sql,
});
