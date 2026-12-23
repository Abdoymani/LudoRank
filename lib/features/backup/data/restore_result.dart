part of 'backup_restore_service.dart';

// What checking or restoring a backup answers with.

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

/// Which files of an export can be restored
/// ([BackupRestoreService.restorableFiles]).
typedef RestorableFiles = ({bool database, bool json});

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
