import 'package:drift/drift.dart';

class Tournaments extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  IntColumn get rounds => integer()();

  TextColumn get status => text()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  /// Game modes this tournament allows: GameMode ids, comma separated
  /// ("fast,hunter"). Added in schema 7; older tournaments are Fast.
  /// Declared last: ALTER TABLE ADD COLUMN appends it at the end.
  TextColumn get gameModes => text().withDefault(const Constant('fast'))();

  @override
  Set<Column> get primaryKey => {id};
}
