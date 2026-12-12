import 'dart:convert';

/// A small log of the app's errors, kept on the device so a user can
/// send it when something goes wrong (temporary, decision 2026-12-10).
///
/// It only keeps the error itself: when, its type, the first line of its
/// message and the top of its stack ([ErrorLogEntry]). Nothing from the
/// app's data is added. The lines after the first, where exceptions put
/// the statement, its parameters or the text being read, are dropped
/// ([ErrorLogEntry.messageOf]). The first line could in theory still
/// hold some text (a player name inside an exception, say), so it is
/// cut to [ErrorLogLimits.maxMessageChars].
abstract interface class ErrorLog {
  /// Adds an error. Never throws, and an error while writing is not
  /// recorded again.
  void record(Object error, StackTrace? stack, {String source});

  /// Drops entries past [ErrorLogLimits] (old ones first). Runs at
  /// startup; every write does the same.
  Future<void> prune();

  /// How many entries are kept now.
  Future<int> count();

  /// The path of the log file to share, or null when nothing is
  /// recorded.
  Future<String?> exportFile();

  /// Deletes every entry. True when nothing is left; false when a file
  /// could not be deleted (never throws).
  Future<bool> clear();
}

/// What the log keeps.
abstract final class ErrorLogLimits {
  /// The newest entries kept.
  static const int maxEntries = 200;

  /// The biggest the file gets; the oldest entries go first.
  static const int maxBytes = 256 * 1024;

  /// Entries older than this are dropped.
  static const Duration maxAge = Duration(days: 30);

  /// The first line of an error's message is cut to this many
  /// characters.
  static const int maxMessageChars = 500;

  /// The top stack frames kept.
  static const int maxFrames = 8;

  /// Each kept frame is cut to this many characters.
  static const int maxFrameChars = 300;
}

/// One recorded error.
class ErrorLogEntry {
  /// UTC.
  final DateTime time;

  /// Where it was caught: 'flutter' (FlutterError.onError), 'platform'
  /// (PlatformDispatcher.onError) or 'app'.
  final String source;

  /// The error's runtime type.
  final String type;

  final String message;

  final List<String> frames;

  const ErrorLogEntry({
    required this.time,
    required this.source,
    required this.type,
    required this.message,
    required this.frames,
  });

  /// The entry for [error], cut to [ErrorLogLimits].
  factory ErrorLogEntry.fromError(
    Object error,
    StackTrace? stack, {
    required DateTime time,
    String source = 'app',
  }) {
    String message;
    try {
      message = messageOf(error);
    } catch (_) {
      message = '(no message)';
    }
    var frames = const <String>[];
    try {
      frames =
          [
            for (final line in (stack?.toString() ?? '').split('\n'))
              if (line.trim().isNotEmpty) line.trim(),
          ].take(ErrorLogLimits.maxFrames).map((frame) {
            return _cut(frame, ErrorLogLimits.maxFrameChars);
          }).toList();
    } catch (_) {
      // A stack trace that cannot be printed is left out.
    }
    return ErrorLogEntry(
      time: time.toUtc(),
      source: source,
      type: error.runtimeType.toString(),
      message: _cut(message, ErrorLogLimits.maxMessageChars),
      frames: frames,
    );
  }

  /// What is kept of [error]'s message: its first line only. The lines
  /// after it are where exceptions put data: a SqliteException's
  /// "Causing statement … parameters: …", a FormatException's excerpt
  /// of the text it was reading. For a FormatException only its own
  /// message is kept (never its source).
  static String messageOf(Object error) {
    final text = error is FormatException ? error.message : error.toString();
    final end = text.indexOf(RegExp(r'[\r\n]'));
    return (end < 0 ? text : text.substring(0, end)).trimRight();
  }

  /// The first [max] characters of [text] (whole characters, not half of
  /// one), with "…" when it was longer.
  static String _cut(String text, int max) {
    final runes = text.runes;
    if (runes.length <= max) return text;
    return '${String.fromCharCodes(runes.take(max))}…';
  }

  Map<String, Object?> toJson() => {
    'time': time.toIso8601String(),
    'source': source,
    'type': type,
    'message': message,
    'frames': frames,
  };

  /// One line of the log file.
  String toLine() => jsonEncode(toJson());

  /// Reads a line of the log file; null when it is not an entry.
  static ErrorLogEntry? fromLine(String line) {
    try {
      final json = jsonDecode(line);
      if (json is! Map<String, Object?>) return null;
      final time = DateTime.tryParse(json['time'] as String? ?? '');
      if (time == null) return null;
      return ErrorLogEntry(
        time: time.toUtc(),
        source: json['source'] as String? ?? 'app',
        type: json['type'] as String? ?? '',
        message: json['message'] as String? ?? '',
        frames: [
          for (final frame in json['frames'] as List? ?? const [])
            if (frame is String) frame,
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

/// The entries of [entries] (oldest first) that [ErrorLogLimits] keep at
/// [now]: none older than [ErrorLogLimits.maxAge], at most
/// [ErrorLogLimits.maxEntries], and at most [ErrorLogLimits.maxBytes] as
/// lines. The newest are kept.
List<ErrorLogEntry> keptErrorLogEntries(
  List<ErrorLogEntry> entries,
  DateTime now,
) {
  final oldest = now.toUtc().subtract(ErrorLogLimits.maxAge);
  final kept = <ErrorLogEntry>[];
  var bytes = 0;
  for (final entry in entries.reversed) {
    if (entry.time.isBefore(oldest)) continue;
    if (kept.length >= ErrorLogLimits.maxEntries) break;
    final size = utf8.encode(entry.toLine()).length + 1;
    if (bytes + size > ErrorLogLimits.maxBytes) break;
    bytes += size;
    kept.add(entry);
  }
  return kept.reversed.toList();
}
