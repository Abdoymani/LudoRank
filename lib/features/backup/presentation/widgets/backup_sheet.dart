import 'dart:io';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/features/backup/presentation/weekly_backup_platform.dart';
import 'package:ludo_rank/features/backup/data/backup_restore_service.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';
import 'package:ludo_rank/features/error_log/domain/error_log.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';

/// Opens the system share sheet with the export files. Returns false when
/// the user closed it without sharing.
typedef ShareExport =
    Future<bool> Function(DataExport export, Rect? sharePositionOrigin);

/// Lets the user choose a backup file. Null when they cancelled.
typedef PickBackupFile = Future<File?> Function();

Future<bool> shareExportWithSystemSheet(
  DataExport export,
  Rect? sharePositionOrigin,
) async {
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile(export.databaseFile.path, mimeType: 'application/vnd.sqlite3'),
        XFile(export.jsonFile.path, mimeType: 'application/json'),
      ],
      subject: 'نسخة بيانات LudoRank',
      text: 'نسخة من بيانات LudoRank: ملف قاعدة البيانات (.db) وملف JSON.',
      sharePositionOrigin: sharePositionOrigin,
    ),
  );
  // "unavailable": the platform cannot tell; count it as shared.
  return result.status != ShareResultStatus.dismissed;
}

/// Opens the system share sheet with the error log at [path].
typedef ShareErrorLog = Future<void> Function(String path, Rect? origin);

Future<void> shareErrorLogWithSystemSheet(String path, Rect? origin) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(path, mimeType: 'text/plain')],
      subject: 'سجل أخطاء LudoRank',
      text: 'سجل أخطاء LudoRank: الأخطاء اللي حصلت في التطبيق بس.',
      sharePositionOrigin: origin,
    ),
  );
}

Future<File?> pickBackupFileWithSystemPicker() async {
  final picked = await FilePicker.pickFile(
    dialogTitle: 'اختار ملف النسخة الاحتياطية',
  );
  final path = picked?.path;
  return path == null ? null : File(path);
}

/// Everything the backup screens need, so tests can replace each part.
class BackupDependencies {
  final DataExportService Function() exportService;
  final BackupRestoreService Function() restoreService;
  final AppSettings settings;
  final ShareExport share;
  final PickBackupFile pickFile;
  final DateTime Function() now;

  /// The on-device error log; null hides its section.
  final ErrorLog Function()? errorLog;
  final ShareErrorLog shareErrorLog;

  BackupDependencies({
    required this.exportService,
    required this.restoreService,
    required this.settings,
    this.share = shareExportWithSystemSheet,
    this.pickFile = pickBackupFileWithSystemPicker,
    DateTime Function()? now,
    this.errorLog,
    this.shareErrorLog = shareErrorLogWithSystemSheet,
  }) : now = now ?? DateTime.now;
}

/// Whole days between [from] and [to] by calendar date.
int _daysBetween(DateTime from, DateTime to) {
  final a = DateTime(from.year, from.month, from.day);
  final b = DateTime(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// "آخر نسخة احتياطية: من 3 أيام".
String lastBackupLabel(DateTime? last, DateTime now) {
  if (last == null) return 'لسه ما عملتش ولا نسخة احتياطية';
  final days = _daysBetween(last, now);
  return 'آخر نسخة احتياطية: ${daysAgoLabel(days)}';
}

String daysAgoLabel(int days) {
  if (days <= 0) return 'النهارده';
  if (days == 1) return 'امبارح';
  if (days == 2) return 'من يومين';
  return 'من ${arabicCount(days, one: 'يوم', few: 'أيام')}';
}

/// Under "make a backup": the files are not encrypted (decision
/// 2026-12-10, docs/08).
const String backupNotEncryptedNote =
    'ملف النسخة مش متشفّر: أي حد ياخده يقدر يقرا اللي فيه. ابعته لنفسك '
    'أو لحد بتثق فيه.';

/// Days after the last backup before the home page reminds the user.
const int backupReminderDays = 7;

/// Whether the home page shows the backup reminder.
bool shouldRemindBackup({
  required DateTime? lastBackupAt,
  required DateTime? snoozedUntil,
  required DateTime now,
  required bool hasData,
}) {
  if (!hasData) return false;
  if (snoozedUntil != null && now.isBefore(snoozedUntil)) return false;
  if (lastBackupAt == null) return true;
  return _daysBetween(lastBackupAt, now) >= backupReminderDays;
}

/// An export is being written or checked.
bool _exporting = false;

/// Writes the export, checks that it can be restored (and says so when it
/// cannot), and opens the share sheet. Returns whether the files were
/// shared. The backup time is saved only when one of them can be restored:
/// otherwise the reminder must go on. Does nothing while another export is
/// being written: they share a folder.
Future<bool> exportAndShare(
  BuildContext context,
  BackupDependencies deps, {
  Rect? origin,
}) async {
  if (_exporting) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final DataExport export;
    final RestorableFiles restorable;
    _exporting = true;
    try {
      export = await deps.exportService().export();
      restorable = await deps.restoreService().restorableFiles(export);
    } finally {
      _exporting = false;
    }
    if (!restorable.database || !restorable.json) {
      if (!context.mounted) return false;
      if (!await _confirmPartlyRestorable(context, restorable)) return false;
    }
    final shared = await deps.share(export, origin);
    if (shared && (restorable.database || restorable.json)) {
      await deps.settings.setLastBackupAt(deps.now());
      playUiSound(GameSound.uiSuccess);
    }
    return shared;
  } catch (e) {
    debugPrint('Data export failed: $e');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'حصلت مشكلة في عمل النسخة، جرّب تاني.',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      );
    return false;
  }
}

/// Says which file of a new export to keep, or that neither may come back.
/// Returns whether to go on to the share sheet.
Future<bool> _confirmPartlyRestorable(
  BuildContext context,
  RestorableFiles restorable,
) async {
  // The mark (U+200E) keeps the dot of .db before it in Arabic text.
  final (title, text) = switch (restorable) {
    (database: true, json: _) => (
      'احتفظ بملف \u200E.db',
      'ملف \u200E.json كبير، والتطبيق مش هيقدر يرجّعه. ملف \u200E.db فيه نفس البيانات '
          'وهو اللي هيرجع.',
    ),
    (database: false, json: true) => (
      'احتفظ بملف \u200E.json',
      'ما قدرناش نتأكد إن ملف \u200E.db هيرجع. ملف \u200E.json فيه نفس البيانات وهو '
          'اللي هيرجع.',
    ),
    (database: false, json: false) => (
      'النسخة دي ممكن ما ترجعش',
      'ما قدرناش نتأكد إن التطبيق هيقدر يرجّع الملفات دي. بياناتك على '
          'الموبايل زي ما هي، بس ما تعتمدش على النسخة دي لو هتمسح التطبيق.',
    ),
  };
  final none = !restorable.database && !restorable.json;
  final goOn = none ? 'شاركها برضه' : 'كمّل';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        title,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: Text(
        text,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text(
            'رجوع',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        FilledButton(
          key: const ValueKey('share-anyway'),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(
            goOn,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Checks [file], shows what it holds, asks for confirmation and replaces
/// the data. Returns true when the data was replaced.
Future<bool> restoreFromFile(
  BuildContext context,
  BackupDependencies deps,
  File file,
) async {
  final service = deps.restoreService();
  final messenger = ScaffoldMessenger.of(context);

  void showMessage(String text) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            text,
            textDirection: textDirectionOf(text),
            textAlign: TextAlign.left,
          ),
        ),
      );
  }

  // 1. Check the file (the live data is not touched).
  var closeBusy = _showBusy(context, 'بنفحص الملف...');
  RestorePreview preview;
  try {
    preview = await service.inspect(file);
  } on RestoreFailure catch (e) {
    debugPrint('Backup check failed: $e');
    closeBusy();
    showMessage(e.message);
    return false;
  } catch (e) {
    debugPrint('Backup check failed: $e');
    closeBusy();
    showMessage(const RestoreFailure(RestoreFailureReason.damaged).message);
    return false;
  }
  closeBusy();

  if (!context.mounted) {
    await service.discard(preview);
    return false;
  }

  // 2. Show what it holds and ask.
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => RestorePreviewDialog(preview: preview),
  );

  if (confirmed != true || !context.mounted) {
    await service.discard(preview);
    return false;
  }

  // 3. Keep the current data, then replace it in one transaction.
  closeBusy = _showBusy(context, 'بنسترجع النسخة...');
  try {
    await service.apply(preview);
  } on RestoreFailure catch (e) {
    debugPrint('Restore failed: $e');
    closeBusy();
    showMessage(e.message);
    await service.discard(preview);
    return false;
  }
  closeBusy();

  playUiSound(GameSound.uiSuccess);
  showMessage('النسخة رجعت. بياناتك القديمة اتحفظت لو احتجت ترجعها.');
  return true;
}

/// Shows [text] over the page until the returned function is called. It
/// removes this dialog and no other: the warning of an export that ran
/// meanwhile can be on top of it.
VoidCallback _showBusy(BuildContext context, String text) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                text,
                textDirection: textDirectionOf(text),
                textAlign: TextAlign.left,
              ),
            ),
          ],
        ),
      ),
    ),
  );
  navigator.push(route);
  return () {
    if (route.isActive) navigator.removeRoute(route);
  };
}

String _formatDate(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  final local = time.toLocal();
  return '${local.year}/${two(local.month)}/${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// What a backup holds next to the current data, with the confirmation.
class RestorePreviewDialog extends StatelessWidget {
  final RestorePreview preview;

  const RestorePreviewDialog({super.key, required this.preview});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final backup = preview.counts;
    final current = preview.currentCounts;
    final date = preview.createdAt;

    TableRow row(String label, int inBackup, int now, {bool header = false}) {
      final style = header
          ? theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold)
          : theme.textTheme.bodyMedium;
      return TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              label,
              style: style,
              textDirection: textDirectionOf(label),
              textAlign: TextAlign.left,
            ),
          ),
          Text(
            header ? 'النسخة' : '$inBackup',
            textAlign: TextAlign.center,
            style: style?.copyWith(fontWeight: FontWeight.bold),
            textDirection: textDirectionOf(header ? 'النسخة' : '$inBackup'),
          ),
          Text(
            header ? 'دلوقتي' : '$now',
            textAlign: TextAlign.center,
            style: style,
            textDirection: textDirectionOf(header ? 'دلوقتي' : '$now'),
          ),
        ],
      );
    }

    return AlertDialog(
      title: const Text(
        'استرجاع النسخة؟',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.event_rounded, size: 18, color: accentInk(context)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    date == null
                        ? 'تاريخ النسخة مش معروف'
                        : 'تاريخ النسخة: ${_formatDate(date)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    textDirection: textDirectionOf(
                      date == null
                          ? 'تاريخ النسخة مش معروف'
                          : 'تاريخ النسخة: ${_formatDate(date)}',
                    ),
                    textAlign: TextAlign.left,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Table(
              columnWidths: const {
                0: FlexColumnWidth(2),
                1: FlexColumnWidth(),
                2: FlexColumnWidth(),
              },
              children: [
                row('', 0, 0, header: true),
                row('اللاعبين', backup.players, current.players),
                row('البطولات', backup.tournaments, current.tournaments),
                row('المباريات', backup.matches, current.matches),
                row(
                  'مباريات خلصت',
                  backup.finishedMatches,
                  current.finishedMatches,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: scheme.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'كل البيانات اللي في التطبيق دلوقتي هتتشال ومكانها '
                      'بيانات النسخة. قبل كده هنحفظ نسخة من بياناتك الحالية '
                      'جوه التطبيق، وتقدر ترجعها من نفس المكان.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text(
            'رجوع',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        FilledButton(
          key: const ValueKey('confirm-restore'),
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text(
            'استبدل البيانات',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }
}

/// App-bar action that opens [BackupSheet].
class BackupButton extends StatelessWidget {
  final BackupDependencies Function() dependencies;

  /// Called after a restore replaced the data, and after a new backup.
  final VoidCallback? onChanged;

  const BackupButton({super.key, required this.dependencies, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'النسخ الاحتياطي',
      icon: const Icon(Icons.settings_backup_restore_rounded),
      onPressed: () =>
          showBackupSheet(context, dependencies(), onChanged: onChanged),
    );
  }
}

Future<void> showBackupSheet(
  BuildContext context,
  BackupDependencies deps, {
  VoidCallback? onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) =>
        BackupSheet(deps: deps, pageContext: context, onChanged: onChanged),
  );
}

/// Make a backup, restore one, or bring back the data from before the last
/// restore.
class BackupSheet extends StatefulWidget {
  final BackupDependencies deps;

  /// The page under the sheet: the restore checks and dialogs run there
  /// after the sheet closes.
  final BuildContext pageContext;

  final VoidCallback? onChanged;

  const BackupSheet({
    super.key,
    required this.deps,
    required this.pageContext,
    this.onChanged,
  });

  @override
  State<BackupSheet> createState() => _BackupSheetState();
}

class _BackupSheetState extends State<BackupSheet> {
  bool _busy = false;

  File? _safety;

  List<File> _weekly = const [];

  @override
  void initState() {
    super.initState();
    _loadSafety();
  }

  Future<void> _loadSafety() async {
    final service = widget.deps.restoreService();
    try {
      final files = await service.safetyBackups();
      if (mounted) setState(() => _safety = files.firstOrNull);
    } catch (e) {
      debugPrint('Could not list safety backups: $e');
    }
    try {
      final weekly = await service.weeklyBackups();
      if (mounted) setState(() => _weekly = weekly);
    } catch (e) {
      debugPrint('Could not list weekly backups: $e');
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    final onChanged = widget.onChanged;
    // On the page's context: closing the sheet must not lose the warning.
    final shared = await exportAndShare(
      widget.pageContext,
      widget.deps,
      origin: origin,
    );
    if (mounted) setState(() => _busy = false);
    if (shared) onChanged?.call();
  }

  /// The last error-log result, shown under its buttons. A snackbar would
  /// open on the page behind this sheet, where nobody sees it.
  String? _errorLogNote;

  void _showMessage(String text) {
    setState(() => _errorLogNote = text);
  }

  Future<void> _exportErrorLog(ErrorLog log) async {
    if (_busy) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      final path = await log.exportFile();
      if (!mounted) return;
      if (path == null) {
        _showMessage('مفيش أخطاء متسجلة');
        return;
      }
      // Asked only when there is something to send.
      if (!await _confirmSendErrorLog() || !mounted) return;
      await widget.deps.shareErrorLog(path, origin);
    } catch (e) {
      debugPrint('Error log export failed: $e');
      if (mounted) _showMessage('حصلت مشكلة في تصدير السجل، جرّب تاني.');
    }
  }

  /// The log keeps error messages as they were, and those can hold player
  /// or tournament names: say so before it leaves the phone.
  Future<bool> _confirmSendErrorLog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: const Text(
          'السجل ممكن يكون فيه أسامي لاعبين. تبعته؟',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'رجوع',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
          FilledButton(
            key: const ValueKey('confirm-send-error-log'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'تبعته',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _clearErrorLog(ErrorLog log) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'مسح سجل الأخطاء؟',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        content: const Text(
          'كل الأخطاء المتسجلة على الموبايل هتتمسح. بياناتك مش هتتأثر.',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'رجوع',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
          FilledButton(
            key: const ValueKey('confirm-clear-error-log'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'امسح',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final cleared = await log.clear();
    if (!mounted) return;
    _showMessage(
      cleared ? 'سجل الأخطاء اتمسح.' : 'ما قدرناش نمسح السجل، جرّب تاني.',
    );
  }

  Future<void> _restore({File? file}) async {
    if (_busy) return;
    final navigator = Navigator.of(context);
    final pageContext = widget.pageContext;

    final chosen = file ?? await widget.deps.pickFile();
    if (chosen == null || !mounted) return;

    navigator.pop();
    if (!pageContext.mounted) return;
    final restored = await restoreFromFile(pageContext, widget.deps, chosen);
    if (restored) widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = widget.deps.settings.lastBackupAt;
    final safety = _safety;
    final safetyDate = safety == null
        ? null
        : BackupRestoreService.safetyBackupDate(safety);
    final errorLog = widget.deps.errorLog?.call();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'النسخ الاحتياطي',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            const SizedBox(height: 4),
            Text(
              lastBackupLabel(last, widget.deps.now()),
              style: theme.textTheme.bodyMedium,
              textDirection: textDirectionOf(
                lastBackupLabel(last, widget.deps.now()),
              ),
              textAlign: TextAlign.left,
            ),
            const SizedBox(height: 12),
            _SheetAction(
              key: const ValueKey('backup-export'),
              icon: Icons.ios_share_rounded,
              title: 'اعمل نسخة دلوقتي',
              subtitle: 'ملف .db وملف .json تحفظهم في Drive أو واتساب.',
              busy: _busy,
              onTap: _busy ? null : _export,
            ),
            const SizedBox(height: 6),
            // Decision 2026-12-10 (docs/08): backups are not encrypted.
            Row(
              key: const ValueKey('backup-not-encrypted-note'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_open_rounded,
                  size: 16,
                  color: theme.textTheme.bodySmall?.color,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    backupNotEncryptedNote,
                    style: theme.textTheme.bodySmall,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _SheetAction(
              key: const ValueKey('backup-restore'),
              icon: Icons.restore_page_rounded,
              title: 'استرجاع نسخة',
              subtitle: 'اختار ملف .db أو .json. هتشوف ملخصه قبل أي تغيير.',
              onTap: _busy ? null : () => _restore(),
            ),
            if (safety != null) ...[
              const SizedBox(height: 8),
              _SheetAction(
                key: const ValueKey('backup-undo-restore'),
                icon: Icons.history_rounded,
                title: 'رجّع البيانات اللي كانت قبل آخر استرجاع',
                subtitle: safetyDate == null
                    ? 'نسخة اتحفظت تلقائيًا قبل الاسترجاع.'
                    : 'اتحفظت تلقائيًا ${_formatDate(safetyDate)}.',
                onTap: _busy ? null : () => _restore(file: safety),
              ),
            ],
            // Phones only; on a computer, still offer copies made before.
            if (weeklyBackupSupported || _weekly.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                'نسخ أسبوعية على الموبايل',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
              Text(
                'التطبيق بيحفظ نسخة لوحده كل أسبوع وبيحتفظ بآخر '
                '${BackupRestoreService.keepWeeklyBackups}. دي على الموبايل '
                'نفسه، فلو التطبيق اتمسح بتتمسح معاه: اعمل نسخة برّه كمان.',
                style: theme.textTheme.bodySmall,
                textDirection: textDirectionOf(
                  'التطبيق بيحفظ نسخة لوحده كل أسبوع وبيحتفظ بآخر '
                  '${BackupRestoreService.keepWeeklyBackups}. دي على الموبايل '
                  'نفسه، فلو التطبيق اتمسح بتتمسح معاه: اعمل نسخة برّه كمان.',
                ),
                textAlign: TextAlign.left,
              ),
              for (final (index, file) in _weekly.indexed) ...[
                const SizedBox(height: 8),
                _SheetAction(
                  key: ValueKey('backup-weekly-$index'),
                  icon: Icons.event_repeat_rounded,
                  title: 'رجّع النسخة الأسبوعية',
                  subtitle: _weeklyLabel(file),
                  onTap: _busy ? null : () => _restore(file: file),
                ),
              ],
            ],
            if (errorLog != null) ...[
              const SizedBox(height: 14),
              Text(
                'سجل الأخطاء',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
              Text(
                'لو حصلت مشكلة ابعت السجل ده للي بيطوّر التطبيق. فيه نوع كل '
                'خطأ في آخر 30 يوم ومكانه في الكود، وأول سطر من رسالة الخطأ. '
                'السطر ده نادرًا ممكن يكون فيه اسم أو كلمة من بياناتك.',
                style: theme.textTheme.bodySmall,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
              const SizedBox(height: 8),
              _SheetAction(
                key: const ValueKey('error-log-export'),
                icon: Icons.bug_report_outlined,
                title: 'تصدير سجل الأخطاء',
                subtitle: 'ملف نصي صغير تبعته في واتساب أو الإيميل.',
                onTap: _busy ? null : () => _exportErrorLog(errorLog),
              ),
              const SizedBox(height: 8),
              _SheetAction(
                key: const ValueKey('error-log-clear'),
                icon: Icons.delete_sweep_outlined,
                title: 'مسح سجل الأخطاء',
                subtitle: 'بيمسح الأخطاء المتسجلة بس، مش بياناتك.',
                onTap: _busy ? null : () => _clearErrorLog(errorLog),
              ),
              if (_errorLogNote case final note?) ...[
                const SizedBox(height: 8),
                Text(
                  note,
                  key: const ValueKey('error-log-note'),
                  textDirection: textDirectionOf(note),
                  textAlign: TextAlign.left,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

String _weeklyLabel(File file) {
  final date = BackupRestoreService.safetyBackupDate(file);
  return date == null ? 'نسخة تلقائية.' : 'اتحفظت ${_formatDate(date)}.';
}

class _SheetAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool busy;
  final VoidCallback? onTap;

  const _SheetAction({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.busy = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = accentInk(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(11),
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(icon, color: color),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
          textDirection: textDirectionOf(title),
          textAlign: TextAlign.left,
        ),
        subtitle: Text(
          subtitle,
          textDirection: textDirectionOf(subtitle),
          textAlign: TextAlign.left,
        ),
      ),
    );
  }
}

/// Home-page card shown when the last backup is old (or there is none).
class BackupReminderCard extends StatelessWidget {
  final DateTime? lastBackupAt;
  final DateTime now;
  final VoidCallback onBackup;
  final VoidCallback onLater;

  const BackupReminderCard({
    super.key,
    required this.lastBackupAt,
    required this.now,
    required this.onBackup,
    required this.onLater,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accentInk(context);
    final last = lastBackupAt;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.cloud_upload_outlined, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        last == null
                            ? 'لسه ما عملتش نسخة احتياطية'
                            : 'آخر نسخة احتياطية '
                                  '${daysAgoLabel(_daysBetween(last, now))}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        textDirection: textDirectionOf(
                          last == null
                              ? 'لسه ما عملتش نسخة احتياطية'
                              : 'آخر نسخة احتياطية '
                                    '${daysAgoLabel(_daysBetween(last, now))}',
                        ),
                        textAlign: TextAlign.left,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'احفظ نسخة برّه الموبايل عشان البطولات والنتايج '
                        'ما تضيعش.',
                        style: theme.textTheme.bodySmall,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.left,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onLater,
                  child: const Text(
                    'بعدين',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
                FilledButton.tonal(
                  key: const ValueKey('reminder-backup'),
                  onPressed: onBackup,
                  child: const Text(
                    'اعمل نسخة',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
