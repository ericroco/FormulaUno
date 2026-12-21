import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';
import 'package:formula_uno/features/settings/domain/server_url.dart';

import '../../support/test_database.dart';

ServerUrl url(String raw) => (ServerUrl.parse(raw) as ValidServerUrl).url;

void main() {
  test('reads back the saved server url', () async {
    final store = SettingsStore(await openTestDatabase());
    expect(await store.readServerUrl(), isNull);
    await store.saveServerUrl(url('http://192.168.1.50:8080'));
    expect(await store.readServerUrl(), url('http://192.168.1.50:8080'));
  });

  test('changing server url clears cached leaderboard and cursors', () async {
    final database = await openTestDatabase();
    final store = SettingsStore(database);
    await store.saveServerUrl(url('http://192.168.1.50:8080'));
    await database.insert('sync_cursors', {'track_id': 'valle-andino', 'cursor': 'c', 'last_synced_at_ms': 1});
    await database.insert('leaderboard_entries', {
      'track_id': 'valle-andino',
      'position': 1,
      'driver_id': 'lucia-ferran',
      'driver_name': 'Lucía',
      'team_name': 'Cóndor',
      'best_lap_ms': 78000,
      'best_lap_id': 'id',
      'lap_count': 1,
      'points': 25,
    });
    await store.saveServerUrl(url('http://192.168.1.50:8080'));
    expect(await database.query('sync_cursors'), hasLength(1));
    await store.saveServerUrl(url('http://192.168.1.77:8080'));
    expect(await database.query('sync_cursors'), isEmpty);
    expect(await database.query('leaderboard_entries'), isEmpty);
  });

  test('demo corrupt lap toggle is off by default and persists', () async {
    final store = SettingsStore(await openTestDatabase());
    expect(await store.readDemoCorruptLapEnabled(), isFalse);
    await store.saveDemoCorruptLapEnabled(true);
    expect(await store.readDemoCorruptLapEnabled(), isTrue);
  });
}
