import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/features/backup/data/backup_restore_service.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';
import 'package:ludo_rank/features/backup/presentation/widgets/backup_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_error_log.dart';

final _now = DateTime(2026, 11, 29, 21);

class _FakeExport extends DataExportService {
  final bool fail;
  int calls = 0;

  _FakeExport(AppDatabase db, {this.fail = false})
    : super(
        database: db,
        waitForPendingSaves: () async {},
        outputDirectory: () async => Directory.systemTemp,
      );

  @override
  Future<DataExport> export() async {
    calls++;
    if (fail) throw const FileSystemException('disk full');
    return DataExport(databaseFile: File('a.db'), jsonFile: File('a.json'));
  }
}

class _FakeRestore extends BackupRestoreService {
  RestoreFailure? inspectFailure;
  RestorableFiles restorable = (database: true, json: true);
  RestoreFailure? applyFailure;
  final inspected = <String>[];
  var applied = 0;
  var discarded = 0;
  List<File> safety = const [];

  _FakeRestore(AppDatabase db)
    : super(
        database: db,
        waitForPendingSaves: () async {},
        stagingDirectory: () async => Directory.systemTemp,
        safetyDirectory: () async => Directory.systemTemp,
      );

  /// Holds [inspect] until it completes.
  Completer<void>? inspecting;

  @override
  Future<RestorePreview> inspect(File source) async {
    inspected.add(source.path);
    await inspecting?.future;
    if (inspectFailure != null) throw inspectFailure!;
    return RestorePreview(
      stagingFile: File('staging.db'),
      counts: const BackupCounts(
        players: 8,
        tournaments: 3,
        matches: 21,
        finishedMatches: 19,
      ),
      currentCounts: const BackupCounts(
        players: 2,
        tournaments: 1,
        matches: 0,
        finishedMatches: 0,
      ),
      createdAt: DateTime(2026, 11, 20, 18, 5),
      sourceSchemaVersion: 7,
      fromJson: false,
    );
  }

  @override
  Future<RestorableFiles> restorableFiles(DataExport export) async {
    await checking?.future;
    return restorable;
  }

  /// Holds the check until it completes.
  Completer<void>? checking;

  @override
  Future<File> apply(RestorePreview preview) async {
    if (applyFailure != null) throw applyFailure!;
    applied++;
    return File('before-restore-20261129210000.db');
  }

  @override
  Future<void> discard(RestorePreview preview) async => discarded++;

  @override
  Future<List<File>> safetyBackups() async => safety;

  List<File> weekly = const [];

  @override
  Future<List<File>> weeklyBackups() async => weekly;
}

void main() {
  late AppDatabase db;
  late AppSettings settings;
  late _FakeExport exporter;
  late _FakeRestore restorer;
  late List<DataExport> shared;
  late bool shareResult;
  File? picked;
  late int changes;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
    settings = AppSettings(await SharedPreferences.getInstance());
    exporter = _FakeExport(db);
    restorer = _FakeRestore(db);
    shared = [];
    shareResult = true;
    picked = File('/sdcard/Download/ludorank-20261120-160500.db');
    changes = 0;
  });

  tearDown(() => db.close());

  BackupDependencies deps() => BackupDependencies(
    exportService: () => exporter,
    restoreService: () => restorer,
    settings: settings,
    share: (export, origin) async {
      shared.add(export);
      return shareResult;
    },
    pickFile: () async => picked,
    now: () => _now,
  );

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: [
              BackupButton(dependencies: deps, onChanged: () => changes++),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('النسخ الاحتياطي'));
    await tester.pumpAndSettle();
  }

  group('labels and reminder', () {
    test('how long ago the last backup was', () {
      expect(lastBackupLabel(null, _now), 'لسه ما عملتش ولا نسخة احتياطية');
      expect(daysAgoLabel(0), 'النهارده');
      expect(daysAgoLabel(1), 'امبارح');
      expect(daysAgoLabel(2), 'من يومين');
      expect(daysAgoLabel(5), 'من 5 أيام');
      expect(daysAgoLabel(12), 'من 12 يوم');
      expect(
        lastBackupLabel(_now.subtract(const Duration(days: 3)), _now),
        'آخر نسخة احتياطية: من 3 أيام',
      );
    });

    test('reminds after a week, or when there was never a backup', () {
      bool remind({DateTime? last, DateTime? snoozed, bool hasData = true}) =>
          shouldRemindBackup(
            lastBackupAt: last,
            snoozedUntil: snoozed,
            now: _now,
            hasData: hasData,
          );

      expect(remind(), isTrue);
      expect(remind(hasData: false), isFalse);
      expect(remind(last: _now.subtract(const Duration(days: 6))), isFalse);
      expect(remind(last: _now.subtract(const Duration(days: 7))), isTrue);
      expect(remind(snoozed: _now.add(const Duration(hours: 1))), isFalse);
      expect(remind(snoozed: _now.subtract(const Duration(hours: 1))), isTrue);
    });
  });

  testWidgets('a shared backup saves the backup time', (tester) async {
    await openSheet(tester);
    expect(find.text('لسه ما عملتش ولا نسخة احتياطية'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('backup-export')));
    await tester.pumpAndSettle();

    expect(exporter.calls, 1);
    expect(shared, hasLength(1));
    expect(settings.lastBackupAt, _now);
    expect(changes, 1);
  });

  for (final (files, title, counted) in [
    ((database: true, json: false), 'احتفظ بملف \u200E.db', true),
    ((database: false, json: true), 'احتفظ بملف \u200E.json', true),
    ((database: false, json: false), 'النسخة دي ممكن ما ترجعش', false),
  ]) {
    testWidgets('an export that cannot all be restored says so before it is '
        'shared: $files', (tester) async {
      restorer.restorable = files;
      await openSheet(tester);
      // The sheet's spinner turns behind the dialog: it never settles.
      Future<void> export() async {
        await tester.tap(find.byKey(const ValueKey('backup-export')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      await export();
      expect(find.text(title), findsOneWidget);
      expect(shared, isEmpty);

      await tester.tap(find.text('رجوع'));
      await tester.pumpAndSettle();
      expect(shared, isEmpty);
      expect(settings.lastBackupAt, isNull);

      await export();
      await tester.tap(find.byKey(const ValueKey('share-anyway')));
      await tester.pumpAndSettle();
      expect(shared, hasLength(1));
      // One that may not come back does not stop the reminder.
      expect(settings.lastBackupAt, counted ? _now : isNull);
    });
  }

  testWidgets('closing the sheet while the files are checked keeps the '
      'warning, and a second export does not start meanwhile', (tester) async {
    restorer
      ..restorable = (database: false, json: false)
      ..checking = Completer();
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('backup-export')));
    await tester.pump();
    Navigator.of(tester.element(find.byType(BackupSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(BackupSheet), findsNothing);

    await tester.tap(find.byTooltip('النسخ الاحتياطي'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backup-export')));
    await tester.pumpAndSettle();
    expect(exporter.calls, 1);

    restorer.checking!.complete();
    await tester.pumpAndSettle();
    expect(find.text('النسخة دي ممكن ما ترجعش'), findsOneWidget);
    expect(shared, isEmpty);
  });

  testWidgets('a warning that comes during a restore check: both can be '
      'answered, and no dialog stays behind', (tester) async {
    restorer
      ..restorable = (database: false, json: false)
      ..checking = Completer()
      ..inspecting = Completer();
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('backup-export')));
    await tester.pump();
    Navigator.of(tester.element(find.byType(BackupSheet))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('النسخ الاحتياطي'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backup-restore')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('بنفحص الملف...'), findsOneWidget);

    restorer.checking!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    restorer.inspecting!.complete();
    await tester.pumpAndSettle();
    expect(find.text('بنفحص الملف...'), findsNothing);
    expect(find.text('استرجاع النسخة؟'), findsOneWidget);
    await tester.tap(find.text('رجوع').last);
    await tester.pumpAndSettle();
    expect(find.text('النسخة دي ممكن ما ترجعش'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('share-anyway')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(shared, hasLength(1));
    expect(restorer.discarded, 1);
    expect(changes, 1);
  });

  testWidgets('a closed share sheet is not counted as a backup', (
    tester,
  ) async {
    shareResult = false;
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('backup-export')));
    await tester.pumpAndSettle();

    expect(shared, hasLength(1));
    expect(settings.lastBackupAt, isNull);
    expect(changes, 0);
  });

  testWidgets('a failed export shows a message', (tester) async {
    exporter = _FakeExport(db, fail: true);
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('backup-export')));
    await tester.pumpAndSettle();

    expect(find.text('حصلت مشكلة في عمل النسخة، جرّب تاني.'), findsOneWidget);
    expect(settings.lastBackupAt, isNull);
  });

  testWidgets('restore shows the summary and replaces after confirmation', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('backup-restore')));
    await tester.pumpAndSettle();

    expect(restorer.inspected, [picked!.path]);
    expect(find.text('استرجاع النسخة؟'), findsOneWidget);
    expect(find.text('تاريخ النسخة: 2026/11/20 18:05'), findsOneWidget);
    expect(find.text('21'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(restorer.applied, 0);

    await tester.tap(find.byKey(const ValueKey('confirm-restore')));
    await tester.pumpAndSettle();

    expect(restorer.applied, 1);
    expect(changes, 1);
    expect(find.textContaining('النسخة رجعت'), findsOneWidget);
  });

  testWidgets('going back from the summary changes nothing', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('backup-restore')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رجوع'));
    await tester.pumpAndSettle();

    expect(restorer.applied, 0);
    expect(restorer.discarded, 1);
    expect(changes, 0);
  });

  testWidgets('a file that is not a backup is explained', (tester) async {
    restorer.inspectFailure = const RestoreFailure(
      RestoreFailureReason.newerVersion,
    );
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('backup-restore')));
    await tester.pumpAndSettle();

    expect(find.text('استرجاع النسخة؟'), findsNothing);
    expect(
      find.text(
        const RestoreFailure(RestoreFailureReason.newerVersion).message,
      ),
      findsOneWidget,
    );
    expect(restorer.applied, 0);
  });

  testWidgets('cancelling the file picker does nothing', (tester) async {
    picked = null;
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('backup-restore')));
    await tester.pumpAndSettle();

    expect(restorer.inspected, isEmpty);
    // The sheet stays open.
    expect(find.byKey(const ValueKey('backup-export')), findsOneWidget);
  });

  testWidgets('the data from before the last restore can be brought back', (
    tester,
  ) async {
    restorer.safety = [File('/data/backups/before-restore-20261129190000.db')];
    await openSheet(tester);

    final undo = find.byKey(const ValueKey('backup-undo-restore'));
    expect(undo, findsOneWidget);
    await tester.tap(undo);
    await tester.pumpAndSettle();

    expect(restorer.inspected, [restorer.safety.single.path]);
    await tester.tap(find.byKey(const ValueKey('confirm-restore')));
    await tester.pumpAndSettle();
    expect(restorer.applied, 1);
  });

  testWidgets('a weekly copy on the device can be restored', (tester) async {
    restorer.weekly = [
      File('/data/backups/weekly-20261129190000.db'),
      File('/data/backups/weekly-20261122190000.db'),
    ];
    await openSheet(tester);

    expect(find.text('نسخ أسبوعية على الموبايل'), findsOneWidget);
    final older = find.byKey(const ValueKey('backup-weekly-1'));
    await tester.ensureVisible(older);
    await tester.pumpAndSettle();
    await tester.tap(older);
    await tester.pumpAndSettle();

    expect(restorer.inspected, [restorer.weekly.last.path]);
    await tester.tap(find.byKey(const ValueKey('confirm-restore')));
    await tester.pumpAndSettle();
    expect(restorer.applied, 1);
  });

  testWidgets('a computer with no weekly copies hides the weekly section', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await openSheet(tester);
      expect(find.text('نسخ أسبوعية على الموبايل'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('a computer still lists weekly copies it already has', (
    tester,
  ) async {
    restorer.weekly = [File('/data/backups/weekly-20261129190000.db')];
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await openSheet(tester);
      expect(find.text('نسخ أسبوعية على الموبايل'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('the backup note says the file is not encrypted', (tester) async {
    await openSheet(tester);
    expect(
      find.byKey(const ValueKey('backup-not-encrypted-note')),
      findsOneWidget,
    );
    expect(find.text(backupNotEncryptedNote), findsOneWidget);
    // Without an error log there is no error log section.
    expect(find.byKey(const ValueKey('error-log-export')), findsNothing);
  });

  group('error log', () {
    late FakeErrorLog errorLog;
    late List<String> sharedLogs;

    Future<void> openWithLog(
      WidgetTester tester, {
      bool shareFails = false,
    }) async {
      errorLog = FakeErrorLog();
      sharedLogs = [];
      BackupDependencies withLog() => BackupDependencies(
        exportService: () => exporter,
        restoreService: () => restorer,
        settings: settings,
        now: () => _now,
        errorLog: () => errorLog,
        shareErrorLog: (path, origin) async {
          if (shareFails) throw const FileSystemException('no share');
          sharedLogs.add(path);
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: [BackupButton(dependencies: withLog)]),
          ),
        ),
      );
      await tester.tap(find.byTooltip('النسخ الاحتياطي'));
      await tester.pumpAndSettle();
    }

    /// The result line under the error-log buttons, scrolled into view the
    /// way a person would see it.
    Future<Finder> note(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.byKey(const ValueKey('error-log-note')));
      await tester.pumpAndSettle();
      return find.text(text).hitTestable();
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('an empty log says so instead of sharing', (tester) async {
      await openWithLog(tester);
      expect(find.text('تصدير سجل الأخطاء'), findsOneWidget);
      await tapKey(tester, 'error-log-export');
      expect(await note(tester, 'مفيش أخطاء متسجلة'), findsOneWidget);
      expect(sharedLogs, isEmpty);
    });

    testWidgets('a log with entries is shared after a warning', (tester) async {
      await openWithLog(tester);
      errorLog.path = '/support/ludorank-errors.txt';
      await tapKey(tester, 'error-log-export');
      expect(
        find.text('السجل ممكن يكون فيه أسامي لاعبين. تبعته؟'),
        findsOneWidget,
      );
      expect(sharedLogs, isEmpty);
      await tester.tap(find.byKey(const ValueKey('confirm-send-error-log')));
      await tester.pumpAndSettle();
      expect(sharedLogs, ['/support/ludorank-errors.txt']);
    });

    testWidgets('going back from the warning shares nothing', (tester) async {
      await openWithLog(tester);
      errorLog.path = '/support/ludorank-errors.txt';
      await tapKey(tester, 'error-log-export');
      await tester.tap(find.text('رجوع'));
      await tester.pumpAndSettle();
      expect(
        find.text('السجل ممكن يكون فيه أسامي لاعبين. تبعته؟'),
        findsNothing,
      );
      expect(sharedLogs, isEmpty);
      expect(find.byKey(const ValueKey('error-log-note')), findsNothing);
    });

    testWidgets('a failed export says so', (tester) async {
      await openWithLog(tester, shareFails: true);
      errorLog.path = '/support/ludorank-errors.txt';
      await tapKey(tester, 'error-log-export');
      await tester.tap(find.byKey(const ValueKey('confirm-send-error-log')));
      await tester.pumpAndSettle();
      expect(
        await note(tester, 'حصلت مشكلة في تصدير السجل، جرّب تاني.'),
        findsOneWidget,
      );
    });

    testWidgets('clearing asks first', (tester) async {
      await openWithLog(tester);
      errorLog.path = '/support/ludorank-errors.txt';

      await tapKey(tester, 'error-log-clear');
      expect(find.text('مسح سجل الأخطاء؟'), findsOneWidget);
      await tester.tap(find.text('رجوع'));
      await tester.pumpAndSettle();
      expect(errorLog.cleared, 0);

      await tapKey(tester, 'error-log-clear');
      await tester.tap(find.byKey(const ValueKey('confirm-clear-error-log')));
      await tester.pumpAndSettle();
      expect(errorLog.cleared, 1);
      expect(await note(tester, 'سجل الأخطاء اتمسح.'), findsOneWidget);
    });

    testWidgets('a failed clear says so, not that it worked', (tester) async {
      await openWithLog(tester);
      errorLog
        ..path = '/support/ludorank-errors.txt'
        ..clearSucceeds = false;

      await tapKey(tester, 'error-log-clear');
      await tester.tap(find.byKey(const ValueKey('confirm-clear-error-log')));
      await tester.pumpAndSettle();
      expect(errorLog.cleared, 1);
      expect(
        await note(tester, 'ما قدرناش نمسح السجل، جرّب تاني.'),
        findsOneWidget,
      );
      expect(find.text('سجل الأخطاء اتمسح.'), findsNothing);
    });
  });
}
