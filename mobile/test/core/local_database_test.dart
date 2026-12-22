import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/core/database/local_schema.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/test_database.dart';

void main() {
  test('creates the four tables of the current version', () async {
    final database = await openTestDatabase();
    final rows = await database.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    final tables = rows.map((row) => row['name']).toSet();
    expect(tables, containsAll(['laps', 'leaderboard_entries', 'track_sync_state', 'app_settings']));
    expect(await database.getVersion(), 2);
    await database.close();
  });

  test('check constraint rejects an invalid sync_status', () async {
    final database = await openTestDatabase();
    final insertInvalid = database.insert('laps', {
      'id': 'x',
      'driver_id': 'drv-01',
      'track_id': 'trk-andes',
      'lap_ms': 80000,
      'recorded_at_ms': 0,
      'sync_status': 'perdida',
    });
    await expectLater(insertInvalid, throwsA(isA<DatabaseException>()));
    await database.close();
  });

  test('upgrading from version 1 keeps the laps with the new catalog ids', () async {
    sqfliteFfiInit();
    final directory = await Directory.systemTemp.createTemp('formula_uno_upgrade');
    final path = p.join(directory.path, 'laps.db');
    final oldDatabase = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (database, version) async {
          for (final statement in localSchemaMigrations.first) {
            await database.execute(statement);
          }
        },
      ),
    );
    await oldDatabase.insert('laps', {
      'id': 'x',
      'driver_id': 'kenji-morioka',
      'track_id': 'costa-azul',
      'lap_ms': 80000,
      'recorded_at_ms': 0,
      'sync_status': 'pending',
    });
    await oldDatabase.close();

    final upgraded = await openTestDatabase(path: path);
    final lap = (await upgraded.query('laps')).single;
    expect(lap['driver_id'], 'drv-03');
    expect(lap['track_id'], 'trk-costa');
    await upgraded.close();
    await directory.delete(recursive: true);
  });
}
