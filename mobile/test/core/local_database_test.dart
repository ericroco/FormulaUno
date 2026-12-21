import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/test_database.dart';

void main() {
  test('creates the four tables in version 1', () async {
    final database = await openTestDatabase();
    final rows = await database.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    final tables = rows.map((row) => row['name']).toSet();
    expect(tables, containsAll(['laps', 'leaderboard_entries', 'sync_cursors', 'app_settings']));
    expect(await database.getVersion(), 1);
    await database.close();
  });

  test('check constraint rejects an invalid sync_status', () async {
    final database = await openTestDatabase();
    final insertInvalid = database.insert('laps', {
      'id': 'x',
      'driver_id': 'lucia-ferran',
      'track_id': 'valle-andino',
      'lap_ms': 80000,
      'recorded_at_ms': 0,
      'sync_status': 'perdida',
    });
    await expectLater(insertInvalid, throwsA(isA<DatabaseException>()));
    await database.close();
  });
}
