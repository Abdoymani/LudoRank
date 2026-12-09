// Every old schema the app ever shipped (2..13), as drift dumped it from
// the commit that introduced it (drift_schemas/), upgraded to today's
// schema and compared table by table, column by column and index by index
// with a fresh install. Catches an upgrade that forgets a column, a
// default, a key or an index, which data checks alone can miss.
//
// After changing a table: bump schemaVersion, write the migration, then
//   dart run drift_dev schema dump lib/core/database/database.dart drift_schemas/
//   dart run drift_dev schema generate drift_schemas/ test/core/database/generated/
import 'package:drift_dev/api/migrations_native.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';

import 'generated/schema.dart';

void main() {
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('the newest snapshot is the schema the app opens', () {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    expect(GeneratedHelper.versions.last, db.schemaVersion);
  });

  for (var from = 2; from < 13; from++) {
    test('schema $from upgrades to exactly the current schema', () async {
      final connection = await verifier.startAt(from);
      final db = AppDatabase.forTesting(connection);
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, db.schemaVersion);
    });
  }
}
