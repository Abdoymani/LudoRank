part of 'backup_restore_service.dart';

// What a JSON export may hold, and what older ones leave out.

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

/// The lists of a JSON export, and the first schema whose exports had each.
abstract final class JsonExportLists {
  /// An export from that schema or a later one always holds the list, and
  /// its length in `counts`, even when the list is empty. So a list that is
  /// not there was lost: it never means that someone chose to leave it out
  /// (an export that leaves something out on purpose must say so in a field
  /// of its own). 1 = every export there ever was.
  ///
  /// When a new list is added to the export, add it here with the new schema.
  static const Map<String, int> firstSchema = {
    'players': 1,
    'tournaments': 1,
    'tournamentPlayers': 1,
    'matches': 1,
    'matchPlayers': 1,
    'matchPlayerStats': 9,
  };
}

/// The fields that a list's rows got after the first export, by the list's
/// key, and what each means for a row written before it existed.
abstract final class JsonExportFields {
  /// Every other field was in every export there ever was. An export always
  /// writes all the fields of its schema, an empty one as null (a match
  /// still being played has no `rank`). So a field that is not there was
  /// lost: it is never read as its [before] value, nor as null.
  ///
  /// When a column is added to an exported table, add it here with the new
  /// schema.
  static const Map<String, Map<String, ({int since, Object? before})>> added = {
    'tournaments': {
      'gameModes': (since: 7, before: 'fast'),
      'notes': (since: 12, before: null),
    },
    'matches': {
      'gameMode': (since: 7, before: 'fast'),
      'limitRounds': (since: 9, before: null),
      'limitMinutes': (since: 9, before: null),
      'summaryJson': (since: 9, before: null),
      // Every match started with seat 1.
      'startingSeat': (since: 10, before: 1),
      // There were no finals.
      'isFinal': (since: 11, before: false),
      // Every match had the default colours.
      'seatColors': (since: 13, before: null),
    },
    'matchPlayers': {
      // Nobody had withdrawn.
      'withdrawn': (since: 12, before: false),
    },
  };
}
