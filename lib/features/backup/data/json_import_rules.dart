part of 'backup_restore_service.dart';

// What a JSON export may hold, and what older ones leave out.

/// The limits for a JSON export being restored, all in one place.
///
/// The row limits are far above what a club ever plays (a few hundred
/// matches a year), so a real export never comes close; they only stop a
/// file that would fill the phone's memory. The .db path has [BackupRestoreService.maxFileBytes]
/// (and [BackupRestoreService.maxAppCopyBytes] for the app's own copies)
/// instead (SQLite reads it page by page).
///
/// When a new list is added to the export, add its limit here and check
/// that [maxBytes] still fits years of play.
abstract final class JsonImportLimits {
  /// The biggest JSON file accepted (the whole file is read into memory,
  /// then decoded into maps several times its size). A recorded match has
  /// about 500 actions of 33 bytes each ([MatchActionsJson]) and takes about
  /// 22 KB in all, so this holds about 1,400 of them: years of play. The
  /// .db file of the same export has no such limit in practice (50 MB is
  /// about 2,500 recorded matches, and it is read page by page).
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
    'tournamentTeams': 100000,
    // One item per recorded match; how many actions they hold together is
    // limited by [maxBytes].
    'matchActions': 200000,
  };
}

/// Values for tournament fields that older exports do not have.
abstract final class TournamentJsonDefaults {
  static const Map<String, Object?> values = {
    'gameModes': 'fast',
    // Exports before schema 14 had no team tournaments.
    'teamMode': false,
  };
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
