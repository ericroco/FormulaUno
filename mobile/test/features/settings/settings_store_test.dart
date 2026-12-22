import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';
import 'package:formula_uno/features/settings/domain/server_url.dart';

import '../../support/test_database.dart';

ServerUrl url(String raw) => (ServerUrl.parse(raw) as ValidServerUrl).url;

void main() {
  test('reads back the saved server url', () async {
    final store = SettingsStore(await openTestDatabase());
    expect(await store.readServerUrl(), url('http://10.0.2.2:8080'));
    await store.saveServerUrl(url('http://192.168.1.50:8080'));
    expect(await store.readServerUrl(), url('http://192.168.1.50:8080'));
  });

  test('changing server url clears cached leaderboard and cursors', () async {
    final database = await openTestDatabase();
    final store = SettingsStore(database);
    await store.saveServerUrl(url('http://192.168.1.50:8080'));
    await database.insert('track_sync_state', {'track_id': 'trk-andes', 'server_time': 'c', 'last_synced_at_ms': 1});
    await database.insert('leaderboard_entries', {
      'track_id': 'trk-andes',
      'position': 1,
      'driver_id': 'drv-01',
      'best_lap_ms': 78000,
      'points': 25,
    });
    await store.saveServerUrl(url('http://192.168.1.50:8080'));
    expect(await database.query('track_sync_state'), hasLength(1));
    await store.saveServerUrl(url('http://192.168.1.77:8080'));
    expect(await database.query('track_sync_state'), isEmpty);
    expect(await database.query('leaderboard_entries'), isEmpty);
  });

  test('demo corrupt lap toggle is off by default and persists', () async {
    final store = SettingsStore(await openTestDatabase());
    expect(await store.readDemoCorruptLapEnabled(), isFalse);
    await store.saveDemoCorruptLapEnabled(true);
    expect(await store.readDemoCorruptLapEnabled(), isTrue);
  });
}
