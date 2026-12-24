import 'package:drift/drift.dart';

/// An INTEGER column of a match's recording. A damaged value in it (text
/// or a blob) reads as [unreadable] instead of throwing, so it costs that
/// match its recording, not the match, the lists it is in or the JSON
/// export. (A .db with it is still refused by a restore, which checks the
/// types of all columns.) Other columns keep Drift's own type: damage there
/// must be seen.
class RecordedInt implements CustomSqlType<int> {
  const RecordedInt();

  /// No recording has it: every recorded number is 0 or more.
  static const int unreadable = -1;

  @override
  String sqlTypeName(GenerationContext context) => 'INTEGER';

  @override
  int read(Object fromSql) => fromSql is int ? fromSql : unreadable;

  @override
  Object mapToSqlParameter(int dartValue) => dartValue;

  @override
  String mapToSqlLiteral(int dartValue) => '$dartValue';
}
