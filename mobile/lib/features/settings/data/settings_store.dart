import 'package:sqflite/sqflite.dart';

import '../domain/server_url.dart';

final class SettingsStore {
  SettingsStore(this._database);

  final Database _database;

  static const serverUrlKey = 'server_base_url';
  static const demoCorruptLapKey = 'demo_corrupt_lap_enabled';

  Future<ServerUrl?> readServerUrl() async {
    final raw = await _readValue(_database, serverUrlKey);
    if (raw == null) {
      return null;
    }
    return switch (ServerUrl.parse(raw)) {
      ValidServerUrl(:final url) => url,
      InvalidServerUrl() => null,
    };
  }

  Future<void> saveServerUrl(ServerUrl url) {
    return _database.transaction((transaction) async {
      final current = await _readValue(transaction, serverUrlKey);
      if (current != url.value) {
        await transaction.delete('leaderboard_entries');
        await transaction.delete('sync_cursors');
      }
      await _writeValue(transaction, serverUrlKey, url.value);
    });
  }

  Future<bool> readDemoCorruptLapEnabled() async {
    return await _readValue(_database, demoCorruptLapKey) == 'true';
  }

  Future<void> saveDemoCorruptLapEnabled(bool enabled) {
    return _writeValue(_database, demoCorruptLapKey, enabled ? 'true' : 'false');
  }

  static Future<String?> _readValue(DatabaseExecutor executor, String key) async {
    final rows = await executor.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  static Future<void> _writeValue(DatabaseExecutor executor, String key, String value) async {
    await executor.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
