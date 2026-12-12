import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/bootstrap/error_handlers.dart';
import 'package:ludo_rank/features/error_log/data/file_error_log.dart';
import 'package:ludo_rank/features/error_log/domain/error_log.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../helpers/fake_error_log.dart';

final _start = DateTime.utc(2026, 12, 10, 12);

/// An error whose message records another error while it is printed.
class _LoopingError {
  final ErrorLog log;

  _LoopingError(this.log);

  @override
  String toString() {
    log.record(StateError('inner'), null);
    return 'outer';
  }
}

class _BadToString {
  @override
  String toString() => throw StateError('no');
}

StackTrace _deepStack(int frames) => StackTrace.fromString(
  [
    for (var i = 0; i < frames; i++) '#$i      frame$i (file.dart:$i:1)',
  ].join('\n'),
);

/// 20 frames of 400 characters (each is cut to 300).
final _longStack = StackTrace.fromString(
  [for (var i = 0; i < 20; i++) '#$i ${'f' * 400}'].join('\n'),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late DateTime now;
  late FileErrorLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ludorank_errors_');
    now = _start;
    log = FileErrorLog(directory: () async => dir, now: () => now);
  });

  tearDown(() => dir.delete(recursive: true));

  File logFile() => File('${dir.path}/${FileErrorLog.fileName}');

  test('an entry keeps the time, type, message and top frames', () async {
    log.record(StateError('boom'), _deepStack(3), source: 'flutter');
    await log.flushed();

    final lines = logFile().readAsLinesSync();
    expect(lines, hasLength(1));
    final entry = ErrorLogEntry.fromLine(lines.single)!;
    expect(entry.time, _start);
    expect(entry.source, 'flutter');
    expect(entry.type, 'StateError');
    expect(entry.message, 'Bad state: boom');
    expect(entry.frames, hasLength(3));
    expect(await log.count(), 1);
    expect(await log.exportFile(), logFile().path);
  });

  test('messages and stacks are cut to the limits', () async {
    final long = 'ل' * 1000;
    log.record(Exception(long), _deepStack(20));
    await log.flushed();

    final entry = ErrorLogEntry.fromLine(logFile().readAsLinesSync().single)!;
    // "Exception: " + the message, cut to 500 characters and "…".
    expect(entry.message.runes.length, ErrorLogLimits.maxMessageChars + 1);
    expect(entry.message, endsWith('…'));
    expect(entry.frames, hasLength(ErrorLogLimits.maxFrames));
    expect(entry.frames.first, startsWith('#0 '));

    // A character outside the BMP is never split in half.
    final cut = ErrorLogEntry.fromError('😀' * 600, null, time: _start).message;
    expect(cut, '${'😀' * ErrorLogLimits.maxMessageChars}…');
  });

  test('only the first line of a message is kept, and no data after it', () {
    ErrorLogEntry entry(Object error) =>
        ErrorLogEntry.fromError(error, null, time: _start);

    // A real SqliteException: its later lines hold the statement and its
    // parameters (here a player's name).
    final db = sqlite.sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('CREATE TABLE players (name TEXT UNIQUE)');
    db.execute('INSERT INTO players VALUES (?)', ['منى']);
    late Object sqliteError;
    try {
      db.execute('INSERT INTO players VALUES (?)', ['منى']);
      fail('the second insert should fail');
    } on sqlite.SqliteException catch (e) {
      sqliteError = e;
    }
    expect(sqliteError.toString(), contains('منى'));
    final fromSqlite = entry(sqliteError);
    expect(fromSqlite.message, contains('UNIQUE constraint failed'));
    expect(fromSqlite.message, isNot(contains('منى')));
    expect(fromSqlite.message, isNot(contains('\n')));

    // A FormatException: its message only, never the text it was reading.
    final fromFormat = entry(
      const FormatException('Unexpected character', '{"name": "منى" x}', 15),
    );
    expect(fromFormat.message, 'Unexpected character');

    // Any other error: the lines after the first are dropped.
    final fromState = entry(StateError('save failed\nplayer: منى'));
    expect(fromState.message, 'Bad state: save failed');
    expect(fromState.toLine(), isNot(contains('منى')));
  });

  test('keeps the newest 200 entries', () async {
    for (var i = 0; i < 250; i++) {
      log.record(StateError('e$i'), null);
      if (i % 40 == 0) await log.flushed();
    }
    await log.flushed();

    expect(await log.count(), ErrorLogLimits.maxEntries);
    final lines = logFile().readAsLinesSync();
    expect(ErrorLogEntry.fromLine(lines.last)!.message, 'Bad state: e249');
    expect(ErrorLogEntry.fromLine(lines.first)!.message, 'Bad state: e50');
  });

  test('the file stays under 256 KB', () async {
    for (var i = 0; i < 200; i++) {
      log.record(StateError('$i ${'x' * 600}'), _longStack);
      if (i % 40 == 0) await log.flushed();
    }
    await log.flushed();

    expect(logFile().lengthSync(), lessThanOrEqualTo(ErrorLogLimits.maxBytes));
    final count = await log.count();
    expect(count, lessThan(200));
    expect(count, greaterThan(50));
    final last = ErrorLogEntry.fromLine(logFile().readAsLinesSync().last)!;
    expect(last.message, startsWith('Bad state: 199 '));
  });

  test(
    'entries older than 30 days go at startup and on the next write',
    () async {
      log.record(StateError('old'), null);
      await log.flushed();

      now = _start.add(const Duration(days: 29));
      await log.prune();
      expect(await log.count(), 1);

      now = _start.add(const Duration(days: 31));
      log.record(StateError('new'), null);
      await log.flushed();
      final lines = logFile().readAsLinesSync();
      expect(lines.map((l) => ErrorLogEntry.fromLine(l)!.message), [
        'Bad state: new',
      ]);

      now = _start.add(const Duration(days: 62));
      await log.prune();
      expect(await log.count(), 0);
      expect(await log.exportFile(), isNull);
    },
  );

  test('clear deletes every entry', () async {
    log.record(StateError('a'), null);
    await log.flushed();
    expect(await log.clear(), isTrue);
    expect(logFile().existsSync(), isFalse);
    expect(await log.exportFile(), isNull);
    // Nothing to delete is a success too.
    expect(await log.clear(), isTrue);
  });

  test('clear deletes a temporary file left by a failed write', () async {
    final temp = File('${logFile().path}.tmp')
      ..writeAsStringSync(
        '${ErrorLogEntry.fromError(StateError('left'), null, time: _start).toLine()}\n',
      );
    expect(logFile().existsSync(), isFalse);

    expect(await log.clear(), isTrue);
    expect(temp.existsSync(), isFalse);
  });

  test('clear says so when a file cannot be deleted', () async {
    final failing = FileErrorLog(
      directory: () async => dir,
      now: () => now,
      deleteFile: (file) async {
        if (file.path.endsWith('.tmp')) {
          throw FileSystemException('locked', file.path);
        }
        await file.delete();
      },
    );
    failing.record(StateError('a'), null);
    await failing.flushed();
    final temp = File('${logFile().path}.tmp')..writeAsStringSync('x\n');

    expect(await failing.clear(), isFalse);
    // The other file is still deleted.
    expect(logFile().existsSync(), isFalse);
    expect(temp.existsSync(), isTrue);
  });

  test('a broken line in the file is skipped', () async {
    log.record(StateError('a'), null);
    await log.flushed();
    logFile().writeAsStringSync('not json\n', mode: FileMode.append);
    log.record(StateError('b'), null);
    await log.flushed();
    expect(await log.count(), 2);
  });

  test('never throws when the folder cannot be used', () async {
    final noFolder = FileErrorLog(
      directory: () async => throw const FileSystemException('no folder'),
    );
    noFolder.record(StateError('x'), StackTrace.current);
    await noFolder.flushed();
    expect(await noFolder.count(), 0);
    expect(await noFolder.exportFile(), isNull);
    await noFolder.prune();
    expect(await noFolder.clear(), isFalse);

    // The "folder" is a file: every write fails.
    final file = File('${dir.path}/not-a-folder')..writeAsStringSync('x');
    final blocked = FileErrorLog(directory: () async => Directory(file.path));
    blocked.record(StateError('x'), null);
    await blocked.flushed();
    expect(await blocked.count(), 0);
  });

  test('an error while recording is not recorded again', () async {
    log.record(_LoopingError(log), null);
    log.record(_BadToString(), null);
    await log.flushed();

    final messages = [
      for (final line in logFile().readAsLinesSync())
        ErrorLogEntry.fromLine(line)!.message,
    ];
    expect(messages, ['outer', '(no message)']);
  });

  test('a storm keeps the newest entries while they wait to be written', () {
    // All 60 are recorded before the first write starts.
    const total = 60;
    for (var i = 0; i < total; i++) {
      log.record(StateError('e$i'), null);
    }
    return log.flushed().then((_) {
      final messages = [
        for (final line in logFile().readAsLinesSync())
          ErrorLogEntry.fromLine(line)!.message,
      ];
      expect(messages, [
        for (var i = total - FileErrorLog.maxPending; i < total; i++)
          'Bad state: e$i',
      ]);
    });
  });

  group('handlers', () {
    late FlutterExceptionHandler? savedFlutter;
    late ErrorCallback? savedPlatform;

    setUp(() {
      savedFlutter = FlutterError.onError;
      savedPlatform = PlatformDispatcher.instance.onError;
    });

    tearDown(() {
      FlutterError.onError = savedFlutter;
      PlatformDispatcher.instance.onError = savedPlatform;
    });

    test('record the error, then call the handler that was there', () {
      final fake = FakeErrorLog();
      final flutterSeen = <Object>[];
      final platformSeen = <Object>[];
      FlutterError.onError = (details) => flutterSeen.add(details.exception);
      PlatformDispatcher.instance.onError = (error, stack) {
        platformSeen.add(error);
        return true;
      };

      installErrorLogHandlers(fake);

      final widgetError = StateError('build');
      FlutterError.reportError(FlutterErrorDetails(exception: widgetError));
      expect(flutterSeen, [widgetError]);

      final asyncError = StateError('async');
      final handled = PlatformDispatcher.instance.onError!(
        asyncError,
        StackTrace.current,
      );
      expect(handled, isTrue, reason: 'the old handler decides');
      expect(platformSeen, [asyncError]);

      expect(fake.recorded, [
        (widgetError, 'flutter'),
        (asyncError, 'platform'),
      ]);
    });

    test('without an old platform handler the engine still prints it', () {
      final fake = FakeErrorLog();
      PlatformDispatcher.instance.onError = null;
      installErrorLogHandlers(fake);
      expect(
        PlatformDispatcher.instance.onError!(StateError('x'), StackTrace.empty),
        isFalse,
      );
      expect(fake.recorded, hasLength(1));
    });
  });
}
