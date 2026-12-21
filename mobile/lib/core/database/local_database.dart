import 'package:sqflite/sqflite.dart';

import 'local_schema.dart';

const localDatabaseFileName = 'formula_uno.db';

abstract final class LocalDatabase {
  static Future<Database> open({
    required DatabaseFactory factory,
    required String path,
    bool singleInstance = true,
  }) {
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: localSchemaVersion,
        singleInstance: singleInstance,
        onCreate: (database, version) => _migrate(database, from: 0, to: version),
        onUpgrade: (database, oldVersion, newVersion) =>
            _migrate(database, from: oldVersion, to: newVersion),
      ),
    );
  }

  static Future<void> _migrate(Database database, {required int from, required int to}) async {
    final batch = database.batch();
    for (final statements in localSchemaMigrations.sublist(from, to)) {
      for (final statement in statements) {
        batch.execute(statement);
      }
    }
    await batch.commit(noResult: true);
  }
}
