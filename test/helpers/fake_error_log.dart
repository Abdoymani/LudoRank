import 'package:ludo_rank/features/error_log/domain/error_log.dart';

/// An [ErrorLog] in memory for tests.
///
/// [recorded] keeps each error with its source; [path] is what
/// [exportFile] returns; [clearSucceeds] decides what [clear] returns.
class FakeErrorLog implements ErrorLog {
  final recorded = <(Object, String)>[];

  /// The errors alone, in the order they were recorded.
  List<Object> get errors => [for (final (error, _) in recorded) error];

  String? path;

  var cleared = 0;

  bool clearSucceeds = true;

  @override
  void record(Object error, StackTrace? stack, {String source = 'app'}) =>
      recorded.add((error, source));

  @override
  Future<bool> clear() async {
    cleared++;
    if (!clearSucceeds) return false;
    recorded.clear();
    path = null;
    return true;
  }

  @override
  Future<int> count() async => path == null ? recorded.length : 1;

  @override
  Future<String?> exportFile() async => path;

  @override
  Future<void> prune() async {}
}
