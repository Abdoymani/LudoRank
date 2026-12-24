import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/backup/data/match_actions_json.dart';

/// The two files of one export.
class DataExport {
  /// A complete SQLite copy of the database (VACUUM INTO).
  final File databaseFile;

  /// Every row of every table as JSON, with schemaVersion and exportedAt.
  final File jsonFile;

  const DataExport({required this.databaseFile, required this.jsonFile});

  List<File> get files => [databaseFile, jsonFile];
}

/// Writes the user's data to files that can be shared or kept outside the
/// app (Files, Drive, WhatsApp...).
///
/// Export only: nothing here reads a file back into the app.
class DataExportService {
  /// Marks a JSON file as a LudoRank export.
  static const format = 'ludorank-export';

  /// How much JSON is gathered before it is written to the file.
  static const _partLength = 64 * 1024;

  final AppDatabase _database;

  /// Waits for board saves still being written (see DatabaseCheckpointer).
  final Future<void> Function() _waitForPendingSaves;

  /// Where the files are written; the share sheet copies them from there.
  final Future<Directory> Function() _outputDirectory;

  final DateTime Function() _now;

  DataExportService({
    required AppDatabase database,
    required Future<void> Function() waitForPendingSaves,
    required Future<Directory> Function() outputDirectory,
    DateTime Function()? now,
  }) : _database = database,
       _waitForPendingSaves = waitForPendingSaves,
       _outputDirectory = outputDirectory,
       _now = now ?? DateTime.now;

  Future<DataExport> export() async {
    await _waitForPendingSaves();
    await _database.checkpointWal();

    final exportedAt = _now().toUtc();
    final stamp = _fileStamp(exportedAt);

    // One folder for all exports; older ones are removed so the cache
    // does not grow with every export.
    final root = Directory(p.join((await _outputDirectory()).path, 'export'));
    if (await root.exists()) await root.delete(recursive: true);
    await root.create(recursive: true);

    final databaseFile = File(p.join(root.path, 'ludorank-$stamp.db'));
    final jsonFile = File(p.join(root.path, 'ludorank-$stamp.json'));

    // VACUUM INTO writes a compact, self-contained copy (no -wal file) of
    // one consistent snapshot, even while the app keeps the database open.
    await _database.customStatement('VACUUM INTO ?', [databaseFile.path]);

    final file = await jsonFile.open(mode: FileMode.write);
    try {
      await _writeJson(file, exportedAt: exportedAt);
      await file.flush();
    } finally {
      await file.close();
    }

    return DataExport(databaseFile: databaseFile, jsonFile: jsonFile);
  }

  /// Writes the JSON content of an export, read in one transaction so the
  /// lists agree with each other. A part is written as soon as it is ready:
  /// held in memory together, the recorded matches would take many times
  /// the size of the file. Not indented: match_actions would grow several
  /// times over.
  Future<void> _writeJson(
    RandomAccessFile file, {
    required DateTime exportedAt,
  }) {
    const serializer = _ExportValueSerializer();
    final db = _database;

    return db.transaction(() async {
      Future<int> count(TableInfo<Table, Object?> table) async {
        final all = countAll();
        final row = await (db.selectOnly(table)..addColumns([all])).getSingle();
        return row.read(all)!;
      }

      final part = StringBuffer();
      Future<void> writePart({int from = 0}) async {
        if (part.length < from) return;
        await file.writeString(part.toString());
        part.clear();
      }

      Future<void> writeList(String key, Stream<Object?> items) async {
        part.write(',${jsonEncode(key)}:[');
        var separator = '';
        await for (final item in items) {
          part
            ..write(separator)
            ..write(jsonEncode(item));
          separator = ',';
          await writePart(from: _partLength);
        }
        part.write(']');
      }

      Stream<Object?> rows(Selectable<DataClass> query) async* {
        for (final row in await query.get()) {
          yield row.toJson(serializer: serializer);
        }
      }

      final head = jsonEncode({
        'format': format,
        'schemaVersion': db.schemaVersion,
        'exportedAt': exportedAt.toUtc().toIso8601String(),
        'counts': {
          'players': await count(db.players),
          'tournaments': await count(db.tournaments),
          'tournamentTeams': await count(db.tournamentTeams),
          'tournamentPlayers': await count(db.tournamentPlayers),
          'matches': await count(db.matches),
          'matchPlayers': await count(db.matchPlayers),
          'matchPlayerStats': await count(db.matchPlayerStats),
          // Actions, though the list below has one item per match.
          'matchActions': await count(db.matchActions),
        },
      });
      // Left open: the lists follow in the same object.
      part.write(head.substring(0, head.length - 1));

      await writeList(
        'players',
        rows(
          db.select(db.players)..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]),
        ),
      );
      await writeList(
        'tournaments',
        rows(
          db.select(db.tournaments)..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]),
        ),
      );
      await writeList(
        'tournamentTeams',
        rows(
          db.select(db.tournamentTeams)..orderBy([
            (t) => OrderingTerm.asc(t.tournamentId),
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]),
        ),
      );
      await writeList(
        'tournamentPlayers',
        rows(
          db.select(db.tournamentPlayers)..orderBy([
            (t) => OrderingTerm.asc(t.tournamentId),
            (t) => OrderingTerm.asc(t.joinedAt),
            (t) => OrderingTerm.asc(t.id),
          ]),
        ),
      );
      await writeList(
        'matches',
        rows(
          db.select(db.matches)..orderBy([
            (t) => OrderingTerm.asc(t.tournamentId),
            (t) => OrderingTerm.asc(t.matchNumber),
          ]),
        ),
      );
      await writeList(
        'matchPlayers',
        rows(
          db.select(db.matchPlayers)..orderBy([
            (t) => OrderingTerm.asc(t.matchId),
            (t) => OrderingTerm.asc(t.seat),
          ]),
        ),
      );
      await writeList(
        'matchPlayerStats',
        rows(
          db.select(db.matchPlayerStats)..orderBy([
            (t) => OrderingTerm.asc(t.matchId),
            (t) => OrderingTerm.asc(t.playerId),
          ]),
        ),
      );
      await writeList('matchActions', _recordedMatches());
      part.write('}');
      await writePart();
    });
  }

  /// The items of the matchActions list, one match at a time.
  Stream<Object?> _recordedMatches() async* {
    final actions = _database.matchActions;
    final ids =
        await (_database.selectOnly(actions, distinct: true)
              ..addColumns([actions.matchId])
              ..orderBy([OrderingTerm.asc(actions.matchId)]))
            .map((row) => row.read(actions.matchId)!)
            .get();
    for (final id in ids) {
      final rows =
          await (_database.select(actions)
                ..where((t) => t.matchId.equals(id))
                ..orderBy([(t) => OrderingTerm.asc(t.seq)]))
              .get();
      yield* Stream.fromIterable(MatchActionsJson.encode(rows));
    }
  }

  /// 2026-11-27T10:30:05Z -> 20261127-103005
  static String _fileStamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}';
  }
}

/// Drift's default JSON values, with dates as UTC ISO-8601 strings
/// ("2026-11-27T10:30:05.000Z") instead of local time or epoch numbers.
class _ExportValueSerializer extends ValueSerializer {
  const _ExportValueSerializer();

  static const _defaults = ValueSerializer.defaults();

  @override
  dynamic toJson<T>(T value) {
    if (value is DateTime) return value.toUtc().toIso8601String();
    return _defaults.toJson<T>(value);
  }

  @override
  T fromJson<T>(dynamic json) => _defaults.fromJson<T>(json);
}
