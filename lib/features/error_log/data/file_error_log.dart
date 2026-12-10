import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:ludo_rank/features/error_log/domain/error_log.dart';

/// [ErrorLog] in one text file (one JSON entry per line) in the app's
/// own support folder.
///
/// Writes run one after the other, off the caller: [record] only queues
/// the entry. Nothing here throws to the caller; a failed read or write
/// is dropped silently (printing or recording it could loop back here).
class FileErrorLog implements ErrorLog {
  /// The log's file name, also the name of the shared file.
  static const String fileName = 'ludorank-errors.txt';

  /// Entries waiting to be written; more than this (an error storm) are
  /// dropped.
  static const int maxPending = 50;

  final Future<Directory> Function() _directory;

  final DateTime Function() _now;

  final _pending = <ErrorLogEntry>[];

  /// True while [record] runs: an error thrown inside it is not recorded.
  bool _recording = false;

  /// The last queued job; every job finishes without an error.
  Future<void> _queue = Future<void>.value();

  FileErrorLog({
    required Future<Directory> Function() directory,
    DateTime Function()? now,
  }) : _directory = directory,
       _now = now ?? DateTime.now;

  @override
  void record(Object error, StackTrace? stack, {String source = 'app'}) {
    if (_recording) return;
    _recording = true;
    try {
      if (_pending.length >= maxPending) return;
      _pending.add(
        ErrorLogEntry.fromError(error, stack, time: _now(), source: source),
      );
      _run(_flush);
    } catch (_) {
      // Never throw from an error handler.
    } finally {
      _recording = false;
    }
  }

  /// Completes when every queued write is done.
  Future<void> flushed() => _queue;

  @override
  Future<void> prune() => _run(() async {
    final entries = await _read();
    final kept = keptErrorLogEntries(entries, _now());
    if (kept.length != entries.length) await _write(kept);
  }).then((_) {});

  @override
  Future<int> count() async =>
      await _run(() async => (await _read()).length) ?? 0;

  @override
  Future<String?> exportFile() => _run<String?>(() async {
    final entries = await _read();
    if (entries.isEmpty) return null;
    return (await _file()).path;
  });

  @override
  Future<void> clear() => _run(() async {
    _pending.clear();
    final file = await _file();
    if (await file.exists()) await file.delete();
  }).then((_) {});

  /// Queues [job] after the others. Its errors are swallowed (null).
  Future<T?> _run<T>(Future<T> Function() job) {
    final result = _queue.then((_) async {
      try {
        return await job();
      } catch (_) {
        return null;
      }
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _flush() async {
    if (_pending.isEmpty) return;
    final added = List.of(_pending);
    _pending.clear();
    final entries = [...await _read(), ...added];
    await _write(keptErrorLogEntries(entries, _now()));
  }

  Future<File> _file() async =>
      File(p.join((await _directory()).path, fileName));

  Future<List<ErrorLogEntry>> _read() async {
    final file = await _file();
    if (!await file.exists()) return [];
    // A file bigger than the limit (written by hand?) is read from its
    // end only.
    final length = await file.length();
    final skip = length > ErrorLogLimits.maxBytes * 2
        ? length - ErrorLogLimits.maxBytes * 2
        : 0;
    final text = await file
        .openRead(skip)
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
    return [
      for (final line in text.split('\n'))
        if (line.trim().isNotEmpty) ?ErrorLogEntry.fromLine(line),
    ];
  }

  Future<void> _write(List<ErrorLogEntry> entries) async {
    final file = await _file();
    if (entries.isEmpty) {
      if (await file.exists()) await file.delete();
      return;
    }
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      entries.map((e) => '${e.toLine()}\n').join(),
      flush: true,
    );
    await temp.rename(file.path);
  }
}
