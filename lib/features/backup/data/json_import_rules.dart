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
